(* gamepilot queue: single checkpoints with attempt budgets and round-robin
   groups, run as one job under one console claim, with progress kept so a
   resume starts where the queue stopped (docs/design/Queue-Runner.md). The
   loop is Program_sequence.Queue_runner; this file runs its steps through
   Checkpoint_families. *)

module Q = Program_sequence.Queue_format
module S = Program_sequence.Queue_state
module Runner = Program_sequence.Queue_runner
module Claim = Console_claim.Claim
module Queue_progress = Program_sequence.Queue_progress

let ( let* ) = Result.bind

let usage =
  "  gamepilot queue run FILE.queue.json [--dry-run] [FLAGS]\n\
  \  gamepilot queue resume RUN_ID [FLAGS]\n\
  \  gamepilot queue status RUN_ID\n"

let run_dir run_id =
  Filename.concat
    (Filename.concat (Run_record.default_runs_dir ()) "queues")
    run_id

let state_path run_id = Filename.concat (run_dir run_id) "queue.json"
let spec_path run_id = Filename.concat (run_dir run_id) "spec.json"

(* Written aside, then renamed: a reader never gets half of it. *)
let save_state (st : S.t) =
  let path = state_path st.run_id in
  let aside = path ^ ".new" in
  Sequence_command.write_json aside (S.to_json st);
  Sys.rename aside path

let load_state run_id =
  let* json = Repo_io.Json_file.read (state_path run_id) in
  S.of_json json

let plan_dir = function
  | Q.Program id -> Programs_command.plan_dir id
  | Q.Plan_dir dir -> Ok dir

let step_flags ~base_flags (step : Q.step) =
  let range = [ "--from"; step.checkpoint; "--to"; step.checkpoint ] in
  (* A plan folder takes no options: the queue's own are for programs. *)
  let opts =
    match step.target with
    | Q.Plan_dir _ -> []
    | Q.Program _ ->
        List.concat_map
          (fun (k, v) -> [ "--options"; k ^ "=" ^ v ])
          step.options
  in
  let mode =
    if List.mem "--mode" base_flags then [] else [ "--mode"; "testing" ]
  in
  range @ mode @ base_flags @ opts

let action_label = function
  | S.Try e -> e.Q.id
  | S.Follow_up (e, i) -> Printf.sprintf "%s on_pass %d" e.Q.id (i + 1)
  | S.Finished -> "finished"

let ending_text (e : Run_record.ending) =
  if e.at = "" then e.reason else e.at ^ ": " ^ e.reason

let failure_texts endings =
  List.filter_map
    (fun (e : Run_record.ending) ->
      if e.result = "pass" then None else Some (ending_text e))
    endings

(* The running entry shows the step that runs, which may be a follow-up. *)
let listed_step (step : Q.step) (e : Queue_progress.entry) :
    Live_run.Series_record.listed_step =
  let state, checkpoint =
    match e.state with
    | Running_now | Stopped_here ->
        (Live_run.Series_record.Running, step.checkpoint)
    | Done -> (Done, e.step.checkpoint)
    | Waiting -> (Waiting, e.step.checkpoint)
    | Out_of_tries -> (Out_of_tries, e.step.checkpoint)
  in
  { title = e.title; checkpoint; state; tries = e.tries; budget = e.budget }

let watch_step (q : Q.t) (st : S.t) ~n action (step : Q.step) =
  Live_run.Series_record.sequence_step ~seq_id:st.run_id ~sequence_id:q.id
    ~title:(q.title ^ ": " ^ action_label action)
    ~step:n
    ~total_steps:(List.length (Q.entries q))
    ~iteration:1 ~total_iterations:1
    ~program:(Q.target_name step.target)
    ~options:step.options
    ~listed:(List.map (listed_step step) (Queue_progress.live_entries q st))
    ()

(* One checkpoint run, its outcome read from its exit and its runs' endings. *)
let run_checkpoint ~base_flags ~held (q : Q.t) st ~n action step =
  Printf.printf "[Queue] run %d: %s (%s %s)\n%!" n (action_label action)
    (Q.target_name step.Q.target)
    step.checkpoint;
  let body () =
    let* dir = plan_dir step.Q.target in
    Checkpoint_families.main dir (step_flags ~base_flags step)
  in
  let result, endings =
    Live_run.Series_watch.with_endings (fun () ->
        Live_run.Series_watch.with_sequence
          (watch_step q st ~n action step)
          body)
  in
  Sequence_command.clear_daemon_opt held;
  match result with
  | _ when Sequence_command.stop_requested_opt held -> S.Stop_asked
  | Error e -> S.Hard e
  | Ok exit ->
      S.classify ~miss_reasons:q.miss_reasons ~exit
        ~endings:(failure_texts endings)

let game_steps ~base_flags ~held q st : Runner.game_steps =
  let n = ref 0 and saved = ref st in
  {
    run_step =
      (fun action step ->
        incr n;
        run_checkpoint ~base_flags ~held q !saved ~n:!n action step);
    save_progress =
      (fun st ->
        saved := st;
        save_state st);
    stop_requested = (fun () -> Sequence_command.stop_requested_opt held);
  }

let report (st : S.t) ending =
  print_endline (S.summary st);
  (match ending with
  | Runner.All_done -> print_endline "[Queue] done"
  | Runner.Hard_stop why ->
      Printf.printf "[Queue] stopped: %s\n  resume: gamepilot queue resume %s\n"
        why st.run_id
  | Runner.Stopped ->
      Printf.printf
        "[Queue] stopped by request\n  resume: gamepilot queue resume %s\n"
        st.run_id);
  Runner.exit_code ending

let execute ~base_flags q st =
  let st = S.run_by ~pid:(Unix.getpid ()) st in
  let* backend = Sequence_command.backend_from_flags base_flags in
  let run_with target =
    let held = Daemon_process.target_claim target in
    let body () =
      let st, ending = Runner.run (game_steps ~base_flags ~held q st) q st in
      report st ending
    in
    match held with
    | Some h -> Console_hold.with_inherited_claim h body
    | None -> body ()
  in
  Console_hold.with_target backend ~kind:Console_claim.Claim_record.Run
    ~id:st.S.run_id
    ~busy:(fun e -> Console_hold.busy_exit e)
    run_with

let print_entry (e : Q.entry) =
  Printf.printf "    %-20s %s %s, %d attempt(s), %d on_pass\n" e.id
    (Q.target_name e.step.target)
    e.step.checkpoint e.attempts (List.length e.on_pass)

let print_group i (g : Q.group) =
  Printf.printf "  item %d: %d round(s)\n" (i + 1) g.rounds;
  List.iter print_entry g.entries

let dry_run (q : Q.t) =
  Printf.printf "Queue: %s (%s)\n" q.id q.title;
  List.iteri print_group q.groups;
  Ok 0

let start_file file flags q =
  let* base_flags = Console_config.expand_console_flag flags in
  let run_id = Console_hold.run_id q.Q.id in
  let* json = Repo_io.Json_file.read file in
  Sequence_command.write_json (spec_path run_id) json;
  let st = S.init ~run_id q in
  save_state (S.run_by ~pid:(Unix.getpid ()) st);
  Printf.printf "[Queue] %s: progress in %s\n%!" run_id (state_path run_id);
  execute ~base_flags q st

(* An agent's queue on a console asks the scarce-run gate first, as
   gamepilot run does (Scarce_gate_verify). *)
let guarded flags body =
  Scarce_gate_verify.guard ~command:"gamepilot queue" flags body

let run_file file flags =
  let* q = Q.load file in
  if List.mem "--dry-run" flags then dry_run q
  else guarded flags (fun () -> start_file file flags q)

let resume run_id flags =
  guarded flags (fun () ->
      let* st = load_state run_id in
      let* q = Q.load (spec_path run_id) in
      let* base_flags = Console_config.expand_console_flag flags in
      execute ~base_flags q st)

let status run_id =
  let* st = load_state run_id in
  print_endline (S.summary st);
  Ok 0

let main = function
  | "run" :: file :: flags -> run_file file flags
  | "resume" :: run_id :: flags -> resume run_id flags
  | [ "status"; run_id ] -> status run_id
  | _ -> Error ("queue: expected run, resume or status\n" ^ usage)

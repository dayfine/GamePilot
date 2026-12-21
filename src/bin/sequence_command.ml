(* Running, inspecting, resuming, and abandoning multi-program sequences
   (docs/design/Program-Sequences.md). *)

module F = Program_sequence.Sequence_format
module E = Program_sequence.Sequence_expand
module C = Program_sequence.Sequence_check
module S = Program_sequence.Sequence_state
module R = Program_registry
module Cs = Program_registry.Console_state
module Claim = Console_claim.Claim

let ( let* ) = Result.bind

let usage =
  "  gamepilot run FILE.sequence.json [--dry-run] [--options KEY=VALUE] [FLAGS]\n\
  \  gamepilot run --resume SEQ_ID [--after STEP] [FLAGS]\n\
  \  gamepilot sequence info FILE.sequence.json [--options KEY=VALUE]\n\
  \  gamepilot sequence abandon SEQ_ID\n"

let runs_root () = Run_record.default_runs_dir ()

let seq_dir seq_id =
  Filename.concat (Filename.concat (runs_root ()) "sequences") seq_id

let state_path seq_id = Filename.concat (seq_dir seq_id) "sequence.json"
let spec_path seq_id = Filename.concat (seq_dir seq_id) "spec.json"
let opts_path seq_id = Filename.concat (seq_dir seq_id) "options.json"

let rec mkdir_p dir =
  if Sys.file_exists dir then ()
  else (
    mkdir_p (Filename.dirname dir);
    Unix.mkdir dir 0o755)

let write_json path json =
  mkdir_p (Filename.dirname path);
  let text = Yojson.Safe.pretty_to_string json ^ "\n" in
  Out_channel.with_open_text path (fun oc -> Out_channel.output_string oc text)

let read_options_file path =
  let* json = Repo_io.Json_file.read path in
  match json with
  | `Assoc pairs ->
      Json_field.map_list
        (fun (k, v) ->
          match v with
          | `String s -> Ok (k, s)
          | _ -> Error (path ^ ": option values must be strings"))
        pairs
  | _ -> Error (path ^ ": expected JSON object")

let write_options_file path pairs =
  write_json path (`Assoc (List.map (fun (k, v) -> (k, `String v)) pairs))

type parsed_flags = {
  dry_run : bool;
  after : int option;
  options : (string * string) list;
  passthrough : string list;
}

let parse_int_flag flag v =
  match int_of_string_opt v with
  | Some n when n >= 1 -> Ok n
  | _ -> Error (flag ^ " expects a positive step number")

let finish_flags dry_run after opts pass =
  Ok { dry_run; after; options = List.rev opts; passthrough = List.rev pass }

let rec parse_flags_loop dry_run after opts pass = function
  | [] -> finish_flags dry_run after opts pass
  | "--dry-run" :: rest -> parse_flags_loop true after opts pass rest
  | "--after" :: v :: rest ->
      let* n = parse_int_flag "--after" v in
      parse_flags_loop dry_run (Some n) opts pass rest
  | [ "--after" ] -> Error "--after needs a step number"
  | "--options" :: kv :: rest ->
      let* p = Run_options.pair kv in
      parse_flags_loop dry_run after (p :: opts) pass rest
  | [ "--options" ] -> Error "--options needs KEY=VALUE"
  | a :: rest -> parse_flags_loop dry_run after opts (a :: pass) rest

let parse_flags args = parse_flags_loop false None [] [] args

let print_step (c : C.checked_step) =
  Printf.printf "  %2d. [%d/%d] %-24s options=[%s] (%s -> %s)\n" c.step.index
    c.step.iteration c.step.total_iterations c.program.id
    (Run_options.to_text c.checked_options)
    (Cs.to_string c.states.starts_on)
    (Cs.to_string c.states.leaves)

let print_plan (seq : F.t) decls checked =
  Printf.printf "Sequence: %s (%s)\n" seq.id seq.title;
  print_endline "Options:";
  List.iter
    (fun d -> Printf.printf "  --options %s\n" (Run_options.describe d))
    decls;
  Printf.printf "Steps (%d total):\n" (List.length checked);
  List.iter print_step checked

let info file args =
  let* f = parse_flags args in
  let* seq = F.load file in
  let* decls = E.declared_options seq in
  let* exp = E.expand seq ~options:f.options in
  let* checked = C.check ~check_wrap:true exp in
  print_plan seq decls checked;
  Ok 0

let step_flags ~plan_dir base_flags (c : C.checked_step) =
  let* sel =
    Engine_series.Plan_folder.select_optional_range ~plan_dir ~from_id:None
      ~to_id:None
  in
  let range_flags = [ "--from"; sel.from_id; "--to"; sel.to_id ] in
  let opt_flags =
    List.concat_map
      (fun (k, v) -> [ "--options"; k ^ "=" ^ v ])
      (Run_options.pairs c.checked_options)
  in
  Ok (range_flags @ base_flags @ opt_flags)

let run_one_step ~base_flags (c : C.checked_step) =
  let* dir = Programs_command.plan_dir c.program.id in
  let* flags = step_flags ~plan_dir:dir base_flags c in
  Checkpoint_families.main dir flags

let stop_requested_opt = function
  | Some h -> Claim.stop_requested h
  | None -> false

let clear_daemon_opt = function
  | Some h -> ignore (Claim.set_daemon h None)
  | None -> ()

let stop_exit = 130
let save_state st = write_json (state_path st.S.seq_id) (S.to_json st)

let next_iter_steps (c : C.checked_step) rest =
  List.filter
    (fun (x : C.checked_step) ->
      x.step.iteration > c.step.iteration
      || (x.step.iteration = c.step.iteration && x.step.always))
    rest

let run_step_now ~held ~base_flags st (c : C.checked_step) =
  let total_steps = List.length st.S.steps in
  Printf.printf "[Sequence] Step %d/%d (%s, iter %d/%d)\n%!" c.step.index
    total_steps c.program.id c.step.iteration c.step.total_iterations;
  let st = S.mark_step st ~index:c.step.index Running in
  save_state st;
  let seq_step : Live_run.Series_record.sequence_step =
    {
      seq_id = st.S.seq_id;
      sequence_id = st.S.sequence_id;
      title = st.S.title;
      step = c.step.index;
      total_steps;
      iteration = c.step.iteration;
      total_iterations = c.step.total_iterations;
      program = c.program.id;
      options = Run_options.pairs c.checked_options;
    }
  in
  let outcome =
    Live_run.Series_watch.with_sequence seq_step (fun () ->
        run_one_step ~base_flags c)
  in
  clear_daemon_opt held;
  (st, outcome)

let rec run_steps ~held ~base_flags ~on_failure st = function
  | [] -> Ok 0
  | (c : C.checked_step) :: _ when stop_requested_opt held ->
      save_state (S.mark_step st ~index:c.step.index Stopped);
      Ok stop_exit
  | c :: rest ->
      let st, outcome = run_step_now ~held ~base_flags st c in
      after_step ~held ~base_flags ~on_failure st c rest outcome

and after_step ~held ~base_flags ~on_failure st c rest = function
  | Ok 0 ->
      let st = S.mark_step st ~index:c.step.index Passed in
      save_state st;
      run_steps ~held ~base_flags ~on_failure st rest
  | Ok _ when stop_requested_opt held ->
      save_state (S.mark_step st ~index:c.step.index Stopped);
      Ok stop_exit
  | Ok code ->
      let msg = Printf.sprintf "exit code %d" code in
      save_state (S.mark_step st ~index:c.step.index (Failed msg));
      handle_failure ~held ~base_flags ~on_failure st c rest code
  | Error e ->
      save_state (S.mark_step st ~index:c.step.index (Failed e));
      Error e

and handle_failure ~held ~base_flags ~on_failure st c rest code =
  match on_failure with
  | F.Stop -> Ok code
  | F.Next_iteration ->
      run_steps ~held ~base_flags ~on_failure st (next_iter_steps c rest)

(* A game's own flags (Pokémon: --party, --center, ...) pass to each run; the
   backend is read from the engine flags only. Which flags are the game's is
   asked of the game's own parse hooks, so a new game flag can't be missed. *)
let game_valued (game : _ Run_flags.game_flags) f v =
  match game.game_valued game.game_defaults f v with
  | Run_flags.Not_game_flag -> false
  | Bad_value _ | Parsed _ -> true

let rec engine_flags_only (game : _ Run_flags.game_flags) = function
  | f :: v :: rest when game_valued game f v -> engine_flags_only game rest
  | f :: rest when Option.is_some (game.game_switch game.game_defaults f) ->
      engine_flags_only game rest
  | a :: rest -> a :: engine_flags_only game rest
  | [] -> []

let backend_from_flags flags =
  let* rf =
    Run_flags.parse_no_game_flags (engine_flags_only Pokemon_flags.series flags)
  in
  Run_flags.daemon_backend rf Engine_run.Checkpoint_trials.Testing

let execute_checked ~base_flags ~on_failure st remaining =
  let* backend = backend_from_flags base_flags in
  let run_with target =
    let held = Daemon_process.target_claim target in
    let body () = run_steps ~held ~base_flags ~on_failure st remaining in
    match held with
    | Some h -> Console_hold.with_inherited_claim h body
    | None -> body ()
  in
  let* res =
    Console_hold.with_target backend ~kind:Console_claim.Claim_record.Run
      ~id:st.S.seq_id
      ~busy:(fun e -> Ok (Console_hold.busy_exit e))
      run_with
  in
  res

let run_file file args =
  let* f = parse_flags args in
  let* seq = F.load file in
  let* decls = E.declared_options seq in
  let* exp = E.expand seq ~options:f.options in
  let* checked = C.check ~check_wrap:true exp in
  if f.dry_run then (
    print_plan seq decls checked;
    Ok 0)
  else
    let seq_id = Console_hold.run_id seq.id in
    let st = S.init ~seq_id exp in
    write_json (spec_path seq_id) (F.to_json seq);
    write_options_file (opts_path seq_id) f.options;
    save_state st;
    execute_checked ~base_flags:f.passthrough ~on_failure:seq.on_failure st
      checked

let apply_after st = function
  | None -> Ok st
  | Some step ->
      let* st = S.mark_done_by_hand st ~step in
      save_state st;
      Ok st

let resume seq_id args =
  let* f = parse_flags args in
  let* st_json = Repo_io.Json_file.read (state_path seq_id) in
  let* st = S.of_json st_json in
  let* st = apply_after st f.after in
  match S.resume_point st with
  | None ->
      Printf.printf "Sequence %s has no remaining steps to resume.\n" seq_id;
      Ok 0
  | Some from_step ->
      let* seq = F.load (spec_path seq_id) in
      let* options = read_options_file (opts_path seq_id) in
      let* exp = E.expand seq ~options in
      let* checked = C.check exp in
      let remaining =
        List.filter
          (fun (c : C.checked_step) -> c.step.index >= from_step)
          checked
      in
      execute_checked ~base_flags:f.passthrough ~on_failure:seq.on_failure st
        remaining

let abandon seq_id =
  let* st_json = Repo_io.Json_file.read (state_path seq_id) in
  let* st = S.of_json st_json in
  save_state (S.abandon st);
  Printf.printf "Sequence %s marked abandoned.\n" seq_id;
  Ok 0

let main = function
  | "info" :: file :: args -> info file args
  | [ "abandon"; seq_id ] -> abandon seq_id
  | _ -> Error ("sequence: expected 'info FILE' or 'abandon SEQ_ID'\n" ^ usage)

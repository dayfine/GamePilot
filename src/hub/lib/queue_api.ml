module P = Program_sequence.Queue_progress
module Q = Program_sequence.Queue_format
module S = Program_sequence.Queue_state
module Claim = Console_claim.Claim

let ( let* ) = Result.bind
let io = Repo_io.File_io.result
let max_runs = 30

let names dir =
  Result.value (io (fun () -> Array.to_list (Sys.readdir dir))) ~default:[]

let saved_s path =
  Result.value (io (fun () -> (Unix.stat path).Unix.st_mtime)) ~default:0.

let is_folder path = io (fun () -> Sys.is_directory path) = Ok true

(* The runs that hold a console, each with the console. *)
let claimed ~claims_root =
  List.filter_map
    (function key, Claim.Held v -> Some (v.Claim.holder.id, key) | _ -> None)
    (Claim.list ~root:claims_root)

let recent ~claims dir =
  let last_saved name =
    let folder = Filename.concat dir name in
    let queue_json = Filename.concat folder "queue.json" in
    (name, saved_s (if Sys.file_exists queue_json then queue_json else folder))
  in
  names dir
  |> List.filter (fun n -> is_folder (Filename.concat dir n))
  |> List.map last_saved
  |> List.sort (fun (_, a) (_, b) -> Float.compare b a)
  |> List.filteri (fun i (name, _) ->
         i < max_runs || List.mem_assoc name claims)

let load dir name =
  let folder = Filename.concat dir name in
  let read file = Repo_io.Json_file.read (Filename.concat folder file) in
  let* spec = read "spec.json" in
  let* q = Result.map_error (( ^ ) "spec.json: ") (Q.of_json spec) in
  let* progress = read "queue.json" in
  let* st = S.of_json progress in
  Ok (q, st)

(* Every process, not [-p PIDS]: ps refuses the whole list for one pid out of
   its range. *)
let ps_processes () =
  let ic = Unix.open_process_in "ps -axo pid=,stat=,etime=" in
  let lines = In_channel.input_lines ic in
  ignore (Unix.close_process_in ic);
  List.filter_map P.process_of_ps_line lines

(* Windows has no ps: there only a claim shows that a queue is live. *)
let processes () =
  if Sys.win32 then [] else Result.value (io ps_processes) ~default:[]

(* Whether only a look at the processes can tell if it runs. *)
let needs_processes (_, _, loaded) =
  match loaded with
  | Ok (_, { S.pid = Some _; stopped = None; _ }) -> true
  | _ -> false

let is_series_of run_id name =
  let prefix = run_id ^ "-" in
  match Filename.chop_suffix_opt ~suffix:".json" name with
  | Some id when String.starts_with ~prefix id ->
      let n = String.length prefix in
      int_of_string_opt (String.sub id n (String.length id - n)) <> None
  | _ -> false

(* The newest series of a queue run, when it is still going: the numbers start
   again at a resume, so the newest is not the highest. *)
let live_series ~dir series_names run_id =
  let read name =
    match Repo_io.Json_file.read (Filename.concat dir name) with
    | Ok json -> Run_history_series.parse json
    | Error _ -> None
  in
  List.filter (is_series_of run_id) series_names
  |> List.filter_map read
  |> List.sort (fun (a : Run_history_series.t) b ->
         Int.compare b.started_ms a.started_ms)
  |> function
  | newest :: _ when newest.result = "running" -> Some newest
  | _ -> None

let run_going (s : Run_history_series.t) =
  if s.active_run = "" then None else Some s.active_run

let with_live_runs ~runs_dir ~claims (runs : P.t list) =
  let dir = List.fold_left Filename.concat runs_dir [ ".watch"; "series" ] in
  let is_live (r : P.t) = r.state = P.Running in
  let series_names = if List.exists is_live runs then names dir else [] in
  let add (r : P.t) =
    if not (is_live r) then r
    else
      let live = live_series ~dir series_names r.run_id in
      {
        r with
        console = List.assoc_opt r.run_id claims;
        series_id = Option.map (fun s -> s.Run_history_series.series) live;
        run_folder = Option.bind live run_going;
      }
  in
  let runs = List.map add runs in
  List.map (P.with_inner_run runs) runs

let progress ~claims ~now_s processes (run_id, saved_s, loaded) =
  let run (q, (st : S.t)) =
    let is_producer (p : P.process) =
      st.pid = Some p.pid && P.wrote p ~now_s ~saved_s
    in
    let alive =
      List.mem_assoc run_id claims || List.exists is_producer processes
    in
    P.make ~run_id ~saved_s ~alive q st
  in
  Result.map_error (fun e -> (run_id, e)) (Result.map run loaded)

let state_name = function
  | P.Running -> "running"
  | Finished -> "finished"
  | Stopped _ -> "stopped"
  | Not_running -> "not_running"

let entry_state_name = function
  | P.Done -> "done"
  | Running_now -> "running"
  | Waiting -> "waiting"
  | Out_of_tries -> "out_of_tries"
  | Stopped_here -> "stopped"

let step_fields (s : Q.step) state =
  [
    ("program", `String (Filename.basename (Q.target_name s.target)));
    ("checkpoint", `String s.checkpoint);
    ("state", `String (entry_state_name state));
  ]

let follow_up_json (f : P.follow_up) = `Assoc (step_fields f.step f.state)

let entry_json (e : P.entry) =
  `Assoc
    ([
       ("id", `String e.id);
       ("title", `String e.title);
       ("tries", `Int e.tries);
       ("budget", `Int e.budget);
       ("follow_ups", `List (List.map follow_up_json e.follow_ups));
     ]
    @ step_fields e.step e.state)

let opt_string = Option.fold ~none:`Null ~some:(fun s -> `String s)
let ms_per_s = 1000.

let run_json (r : P.t) =
  let reason = match r.state with P.Stopped why -> Some why | _ -> None in
  `Assoc
    [
      ("run_id", `String r.run_id);
      ("queue_id", `String r.queue_id);
      ("title", `String r.title);
      ("state", `String (state_name r.state));
      ("reason", opt_string reason);
      ("console", opt_string r.console);
      ("series_id", opt_string r.series_id);
      ("run_folder", opt_string r.run_folder);
      ("inner_run_id", opt_string r.inner_run_id);
      ("saved_ms", `Int (int_of_float (r.saved_s *. ms_per_s)));
      ("entries", `List (List.map entry_json r.entries));
    ]

let unreadable_json (run_id, why) =
  `Assoc [ ("run_id", `String run_id); ("error", `String why) ]

let list_json ~runs_dir ~claims_root =
  let dir = Filename.concat runs_dir "queues" in
  let claims = claimed ~claims_root in
  let folders =
    List.map
      (fun (name, saved) -> (name, saved, load dir name))
      (recent ~claims dir)
  in
  let processes =
    if List.exists needs_processes folders then processes () else []
  in
  let runs, unreadable =
    List.map (progress ~claims ~now_s:(Unix.gettimeofday ()) processes) folders
    |> List.partition_map (function Ok r -> Left r | Error e -> Right e)
  in
  let runs = P.in_order (with_live_runs ~runs_dir ~claims runs) in
  `Assoc
    [
      ("queues", `List (List.map run_json runs));
      ("unreadable", `List (List.map unreadable_json unreadable));
    ]

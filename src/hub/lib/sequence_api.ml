(* Sequence catalog discovery, state inspection, and launch/resume argv
   builders for gamepilot ui (docs/design/Program-Sequences.md). *)

module F = Program_sequence.Sequence_format
module E = Program_sequence.Sequence_expand
module C = Program_sequence.Sequence_check
module S = Program_sequence.Sequence_state

let ( let* ) = Result.bind
let seq_suffix = ".sequence.json"

type launch_request = {
  console_id : string;
  file : string;
  options : (string * string) list;
}

type resume_request = { console_id : string; after : int option }

let has_suffix s suf =
  let n = String.length s and m = String.length suf in
  n > m && String.sub s (n - m) m = suf

let string_field key fields =
  match List.assoc_opt key fields with
  | Some (`String s) when String.trim s <> "" -> Ok (String.trim s)
  | Some (`String _) -> Error (key ^ " is empty")
  | Some _ -> Error (key ^ " must be a string")
  | None -> Error ("missing " ^ key)

let opt_pos_int_field key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> Ok None
  | Some (`Int n) when n >= 1 -> Ok (Some n)
  | Some (`Int _) -> Error (key ^ " must be >= 1")
  | Some _ -> Error (key ^ " must be an integer")

let decode_option_entry acc (k, v) =
  let* pairs = acc in
  match v with
  | `String s when String.trim s = "" -> Ok pairs
  | `String s -> Ok ((k, String.trim s) :: pairs)
  | `Int n -> Ok ((k, string_of_int n) :: pairs)
  | `Null -> Ok pairs
  | _ -> Error ("option " ^ k ^ " must be a string or integer")

let decode_options fields =
  match List.assoc_opt "options" fields with
  | None | Some `Null -> Ok []
  | Some (`Assoc kvs) ->
      let* rev = List.fold_left decode_option_entry (Ok []) kvs in
      Ok (List.rev rev)
  | Some _ -> Error "options must be a JSON object"

let decode_launch = function
  | `Assoc fields ->
      let* console_id = string_field "console" fields in
      let* file = string_field "file" fields in
      let* options = decode_options fields in
      Ok { console_id; file; options }
  | _ -> Error "expected JSON object"

let decode_resume = function
  | `Assoc fields ->
      let* console_id = string_field "console" fields in
      let* after = opt_pos_int_field "after" fields in
      Ok { console_id; after }
  | _ -> Error "expected JSON object"

let resume_id_of_path path =
  let prefix = "/api/sequences/" and suffix = "/resume" in
  let p = String.length prefix and s = String.length suffix in
  let n = String.length path in
  if
    n > p + s
    && String.sub path 0 p = prefix
    && String.sub path (n - s) s = suffix
  then
    let id = String.sub path p (n - p - s) in
    if String.contains id '/' || id = "" then None else Some id
  else None

let rec find_sequence_files ~rel_prefix dir =
  if not (Sys.file_exists dir && Sys.is_directory dir) then []
  else
    Sys.readdir dir |> Array.to_list |> List.sort String.compare
    |> List.concat_map (visit_entry ~rel_prefix dir)

and visit_entry ~rel_prefix dir name =
  let full = Filename.concat dir name and rel = rel_prefix ^ "/" ^ name in
  if Sys.is_directory full then
    if name = "test" || name = "_build" then []
    else find_sequence_files ~rel_prefix:rel full
  else if has_suffix name seq_suffix then [ (rel, full) ]
  else []

let game_of_steps (steps : F.step_spec list) =
  List.find_map
    (fun (s : F.step_spec) ->
      Option.map
        (fun (p : Program_registry.t) -> (p.game.game_id, p.game.game_name))
        (Program_registry.find s.program))
    steps

let catalog_entry_result (rel, full) =
  let* seq = F.load full in
  let* decls = E.declared_options seq in
  let steps = List.map (fun (s : F.step_spec) -> `String s.program) seq.steps in
  let game_id, game_name =
    Option.value (game_of_steps seq.steps) ~default:("", "")
  in
  Ok
    (`Assoc
       [
         ("id", `String seq.id);
         ("title", `String seq.title);
         ("file", `String rel);
         ("game_id", `String game_id);
         ("game_name", `String game_name);
         ("steps", `List steps);
         ("options", `List (List.map Ui_api.option_json decls));
       ])

let catalog_entry pair = Result.to_option (catalog_entry_result pair)

let catalog_json () =
  match Repo_io.Repo_files.locate "src/games" with
  | None -> `List []
  | Some games_dir ->
      let entries =
        find_sequence_files ~rel_prefix:"src/games" games_dir
        |> List.filter_map catalog_entry
      in
      `List entries

let step_status_fields = function
  | S.Pending -> ("pending", None)
  | Running -> ("running", None)
  | Passed -> ("passed", None)
  | Failed reason -> ("failed", Some reason)
  | Skipped -> ("skipped", None)
  | Stopped -> ("stopped", None)
  | Done_by_hand -> ("done_by_hand", None)

let step_json (r : S.step_record) =
  let status, reason = step_status_fields r.status in
  `Assoc
    ([
       ("index", `Int r.index);
       ("iteration", `Int r.iteration);
       ("program", `String r.program);
       ("series_id", `String r.series_id);
       ("status", `String status);
     ]
    @ Option.fold ~none:[] ~some:(fun s -> [ ("reason", `String s) ]) reason)

let overall_status (st : S.t) =
  let has f = List.exists (fun (r : S.step_record) -> f r.status) st.steps in
  if st.abandoned then "abandoned"
  else if has (function Running -> true | _ -> false) then "running"
  else if has (function Failed _ -> true | _ -> false) then "failed"
  else if has (function Stopped -> true | _ -> false) then "stopped"
  else if S.resume_point st = None then "passed"
  else "pending"

let count_status f steps =
  List.fold_left
    (fun n (r : S.step_record) -> if f r.status then n + 1 else n)
    0 steps

let running_step_index steps =
  List.find_opt (fun (r : S.step_record) -> r.status = S.Running) steps
  |> Option.map (fun (r : S.step_record) -> r.index)

let opt_int = function Some n -> `Int n | None -> `Null

let state_summary_json (st : S.t) =
  let passed =
    count_status
      (function Passed | Done_by_hand -> true | _ -> false)
      st.steps
  in
  let failed =
    count_status (function Failed _ -> true | _ -> false) st.steps
  in
  let resume = S.resume_point st in
  `Assoc
    [
      ("seq_id", `String st.seq_id);
      ("sequence_id", `String st.sequence_id);
      ("title", `String st.title);
      ("status", `String (overall_status st));
      ("abandoned", `Bool st.abandoned);
      ("total_steps", `Int (List.length st.steps));
      ("passed_steps", `Int passed);
      ("failed_steps", `Int failed);
      ("running_step", opt_int (running_step_index st.steps));
      ("resume_point", opt_int resume);
      ("steps", `List (List.map step_json st.steps));
    ]

let read_sequence_state dir name =
  let path = Filename.concat (Filename.concat dir name) "sequence.json" in
  if not (Sys.file_exists path) then None
  else
    match Repo_io.Json_file.read path with
    | Error _ -> None
    | Ok json -> Result.to_option (S.of_json json)

let runs_json ~runs_dir =
  let dir = Filename.concat runs_dir "sequences" in
  if not (Sys.file_exists dir && Sys.is_directory dir) then `List []
  else
    Sys.readdir dir |> Array.to_list
    |> List.sort (fun a b -> String.compare b a)
    |> List.filter_map (read_sequence_state dir)
    |> List.map state_summary_json
    |> fun xs -> `List xs

let list_json ~runs_dir =
  `Assoc [ ("catalog", catalog_json ()); ("sequences", runs_json ~runs_dir) ]

let resolve_sequence_file path =
  if Sys.file_exists path then Ok path
  else
    match Repo_io.Repo_files.locate path with
    | Some p -> Ok p
    | None -> Error ("sequence file not found: " ^ path)

let watch_flags ?listen ~runs_dir (console : Console_config.console) =
  let listen_args =
    match listen with
    | Some addr when addr <> "" && addr <> "127.0.0.1" -> [ "--listen"; addr ]
    | _ -> []
  in
  let runs_args =
    if String.trim runs_dir <> "" then [ "--runs-dir"; runs_dir ] else []
  in
  [ "--console"; console.id; "--watch" ] @ listen_args @ runs_args

let build_launch_argv ~gamepilot ?listen ~runs_dir ~console req =
  let* resolved = resolve_sequence_file req.file in
  let* seq = F.load resolved in
  let* exp = E.expand seq ~options:req.options in
  let* _checked = C.check ~check_wrap:true exp in
  let opt_args =
    List.concat_map (fun (k, v) -> [ "--options"; k ^ "=" ^ v ]) req.options
  in
  let argv =
    [ gamepilot; "run"; resolved ]
    @ watch_flags ?listen ~runs_dir console
    @ opt_args
  in
  Ok (seq.id, argv)

let build_resume_argv ~gamepilot ?listen ~runs_dir ~console ~seq_id req =
  let path =
    Filename.concat
      (Filename.concat (Filename.concat runs_dir "sequences") seq_id)
      "sequence.json"
  in
  let* json = Repo_io.Json_file.read path in
  let* st = S.of_json json in
  let* () =
    if st.abandoned then Error ("sequence " ^ seq_id ^ " was abandoned")
    else Ok ()
  in
  let after_args =
    match req.after with Some n -> [ "--after"; string_of_int n ] | None -> []
  in
  let argv =
    [ gamepilot; "run"; "--resume"; seq_id ]
    @ after_args
    @ watch_flags ?listen ~runs_dir console
  in
  Ok argv

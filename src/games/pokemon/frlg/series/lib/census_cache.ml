let ( let* ) = Result.bind
let config_env = "GAMEPILOT_FRLG_CONFIG"
let dir_perm = 0o755

type save = Console of string | Mgba_state of string

let default_dir () =
  Filename.concat (Repo_io.Repo_files.data_dir config_env "frlg") "census"

let dir_of = function Some d -> d | None -> default_dir ()

let key = function
  | Console id -> "console-" ^ id
  | Mgba_state path -> "mgba-" ^ Digest.to_hex (Digest.string path)

let census_path ?dir save = Filename.concat (dir_of dir) (key save ^ ".json")
let pass_path ?dir save = Filename.concat (dir_of dir) (key save ^ ".last-pass")

let mtime path =
  if Sys.file_exists path then Some (Unix.stat path).st_mtime else None

let rec ensure_dir d =
  if d <> "" && d <> "." && d <> "/" && not (Sys.file_exists d) then (
    ensure_dir (Filename.dirname d);
    Unix.mkdir d dir_perm)

let store ?dir save ~census_file =
  ensure_dir (dir_of dir);
  Run_record.copy_file ~src:census_file ~dst:(census_path ?dir save)

let mark_pass ?dir save =
  ensure_dir (dir_of dir);
  Out_channel.with_open_text (pass_path ?dir save) (fun oc ->
      output_string oc (string_of_int (Run_record.now_ms ())))

(* What a census must be newer than: the save's last passing checkpoint, and
   on mGBA the start state itself. *)
let changed_since ?dir save =
  let state = match save with Mgba_state p -> mtime p | Console _ -> None in
  List.filter_map Fun.id [ mtime (pass_path ?dir save); state ]

let fresh ?dir save =
  match mtime (census_path ?dir save) with
  | Some written
    when List.for_all (fun t -> written > t) (changed_since ?dir save) ->
      Some (census_path ?dir save)
  | _ -> None

let load path =
  let* json = Repo_io.Json_file.read path in
  Frlg_actions.Census_ledger.of_census_json ~where:(path ^ ": ") json

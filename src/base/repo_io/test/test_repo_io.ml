(* Repo_io: Repo_files.locate, require, read_bytes, read_json and data_dir tested against the repo
   layout and explicit environment variables (no external mocks). *)

open Repo_io

let locate_found () =
  match Repo_files.locate "AGENTS.md" with
  | Some _ -> "found"
  | None -> "missing"

let locate_missing () =
  match Repo_files.locate "definitely-does-not-exist-gamepilot.xyz" with
  | Some _ -> "found"
  | None -> "missing"

let data_dir_default () =
  let dir = Repo_files.data_dir "GAMEPILOT_TEST_UNSET_VAR_XYZ" "runs" in
  let suffix =
    List.fold_left Filename.concat ".local" [ "share"; "gamepilot"; "runs" ]
  in
  let len_d = String.length dir and len_s = String.length suffix in
  if len_d >= len_s && String.sub dir (len_d - len_s) len_s = suffix then "ok"
  else "unexpected: " ^ dir

let locate_in_found () =
  let dir = Filename.temp_file "repo_io_share_" "" in
  Sys.remove dir;
  Sys.mkdir dir 0o755;
  let rel = "sample.txt" in
  let full = Filename.concat dir rel in
  let oc = open_out full in
  output_string oc "ok";
  close_out oc;
  let got =
    match
      Repo_files.locate_in ~roots:[ "/nonexistent-gamepilot-root"; dir ] rel
    with
    | Some p when p = full -> "found"
    | Some p -> "wrong: " ^ p
    | None -> "missing"
  in
  Sys.remove full;
  Sys.rmdir dir;
  got

let default_daemon_dev () =
  let d = Repo_files.default_daemon () in
  if d = "daemon/build/gamepilot_daemon" || Sys.file_exists d then "ok"
  else "unexpected: " ^ d

let case name input expectation : Table_test.case = { name; input; expectation }
let shown = function Ok v -> "ok " ^ v | Error e -> "error " ^ e
let missing = "/definitely/not/here/gamepilot.json"
let file_io_value () = shown (File_io.result (fun () -> "read"))

let file_io_sys_error () =
  match File_io.result (fun () -> In_channel.with_open_bin missing ignore) with
  | Error e when String.ends_with ~suffix:"No such file or directory" e ->
      "error"
  | other -> shown (Result.map (fun () -> "") other)

let file_io_read_missing () =
  Result.fold
    ~ok:(fun _ -> "read")
    ~error:(fun _ -> "error")
    (File_io.read missing)

let file_io_unix_error () =
  shown
    (File_io.result (fun () ->
         ignore (Unix.stat missing);
         ""))

let file_io_json_error () =
  match
    File_io.result
      ~json_error:(fun e -> "custom: " ^ e)
      (fun () -> Yojson.Safe.to_string (Yojson.Safe.from_string "{"))
  with
  | Error e when String.starts_with ~prefix:"custom: " e -> "custom"
  | other -> shown other

let json_file_names_file () =
  let path = Filename.temp_file "repo_io_" ".json" in
  Out_channel.with_open_bin path (fun oc -> output_string oc "{");
  let read = Json_file.read path in
  Sys.remove path;
  match read with
  | Error e when String.starts_with ~prefix:(Filename.basename path ^ ": ") e ->
      "named"
  | Error e -> "unnamed: " ^ e
  | Ok _ -> "parsed"

let require_missing () =
  shown (Repo_files.require "definitely-does-not-exist-gamepilot.xyz")

let read_bytes_agents () =
  match Repo_files.read_bytes "AGENTS.md" with
  | Ok text when String.starts_with ~prefix:"# AGENTS.md" text -> "read"
  | other -> shown other

let fragments = "src/games/pokemon/frlg/fragments/fragments.json"

let read_json_object () =
  match Repo_files.read_json fragments with
  | Ok (`Assoc _) -> "object"
  | Ok _ -> "not an object"
  | Error e -> "error " ^ e

let read_json_missing () =
  Result.fold
    ~ok:(fun _ -> "parsed")
    ~error:Fun.id
    (Repo_files.read_json "definitely-does-not-exist-gamepilot.json")

(* Gzip_file, on a scratch file; a machine with no gzip has nothing to check. *)
let gzip_case name check expectation =
  case name
    (fun () -> if Gzip_file.available () then check () else expectation)
    expectation

let write path text =
  Out_channel.with_open_bin path (fun oc -> output_string oc text)

let scratch text =
  let path = Filename.concat (Filename.temp_dir "repo_io_gzip" "") "log.txt" in
  write path text;
  path

let lines = String.concat "\n" (List.init 200 (Printf.sprintf "line %d"))

let gzip_pack () =
  let path = scratch lines in
  let packed = path ^ Gzip_file.suffix in
  match Gzip_file.pack path with
  | Error e -> "error " ^ e
  | Ok () when Sys.file_exists path -> "the plain file is still there"
  | Ok () when Gzip_file.contents path <> Ok lines -> "read back by its name"
  | Ok () when Gzip_file.contents packed <> Ok lines -> "read back packed"
  | Ok () -> "packed"

let gzip_pack_taken () =
  let path = scratch lines in
  write (path ^ Gzip_file.suffix) "taken";
  match Gzip_file.pack path with
  | Error _ when Gzip_file.contents path = Ok lines -> "refused"
  | Error _ -> "refused, and the file changed"
  | Ok () -> "packed"

let old_s = 1_000_000_000.

let gzip_pack_times () =
  let path = scratch lines in
  Unix.utimes path old_s old_s;
  match Gzip_file.pack path with
  | Ok () when (Unix.stat (path ^ Gzip_file.suffix)).st_mtime = old_s -> "kept"
  | Ok () -> "new times"
  | Error e -> "error " ^ e

let gzip_contents_plain () =
  shown (Result.map (fun _ -> "read") (Gzip_file.contents (scratch lines)))

let () =
  Table_test.run "repo_io"
    [
      gzip_case "Gzip_file.pack: the packed file takes the plain one's place"
        gzip_pack "packed";
      gzip_case "Gzip_file.pack: a taken name is refused, the file as it was"
        gzip_pack_taken "refused";
      gzip_case "Gzip_file.pack: the packed file has the plain one's times"
        gzip_pack_times "kept";
      case "Gzip_file.contents: a plain file as it is" gzip_contents_plain
        "ok read";
      case "locate finds AGENTS.md from a nested dune test directory"
        locate_found "found";
      case "locate returns None for a missing path" locate_missing "missing";
      case "locate_in finds a file in a packaged share root" locate_in_found
        "found";
      case "default_daemon returns dev default or existing packaged binary"
        default_daemon_dev "ok";
      case "data_dir falls back to <home>/.local/share/gamepilot/<name>"
        data_dir_default "ok";
      case "File_io.result: a value is Ok" file_io_value "ok read";
      case "File_io.result: Sys_error becomes its message" file_io_sys_error
        "error";
      case "File_io.result: Unix_error names the call" file_io_unix_error
        "error stat: No such file or directory";
      case "File_io.result: a JSON error goes through json_error"
        file_io_json_error "custom";
      case "File_io.read: a file that is missing" file_io_read_missing "error";
      case "Json_file.read: a JSON error names the file" json_file_names_file
        "named";
      case "require: a missing path says to run in the repo" require_missing
        "error definitely-does-not-exist-gamepilot.xyz not found from here: \
         run in the repo";
      case "read_bytes: the bytes of a repo file" read_bytes_agents "read";
      case "read_json: a repo JSON file" read_json_object "object";
      case "read_json: a missing file is the require error" read_json_missing
        "definitely-does-not-exist-gamepilot.json not found from here: run in \
         the repo";
    ]

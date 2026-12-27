module P = Runs_gc_policy

let io f = Repo_io.File_io.result f
let ( let* ) = Result.bind
let ms_per_s = 1000.

type report = { folders : int; bytes : int; errors : string list }

let last_write_s dir = Result.to_option (File_tree.newest_mtime dir)

let ended_ms = function
  | `Assoc fields -> List.assoc_opt "ended_ms" fields
  | _ -> None

(* run.json's ended_ms whatever the result, else the folder's last write. *)
let ended dir =
  match
    Result.map ended_ms
      (Repo_io.Json_file.read (Filename.concat dir "run.json"))
  with
  | Ok (Some (`Int ms)) -> Some (float_of_int ms /. ms_per_s)
  | Ok _ | Error _ -> last_write_s dir

(* lstat: a symlink is not a kept folder. *)
let is_kept_folder ~kept_dir name =
  (not (String.starts_with ~prefix:"." name))
  &&
  match io (fun () -> (Unix.lstat (Filename.concat kept_dir name)).st_kind) with
  | Ok S_DIR -> true
  | Ok _ | Error _ -> false

let kept ~runs_dir ~kept_dir name : P.kept =
  {
    of_run = name;
    ended = ended (Filename.concat kept_dir name);
    holds = Kept_files.saved ~kept_dir ~run:name;
    run_there = Sys.file_exists (Filename.concat runs_dir name);
  }

(* The bytes the kept folder holds; on --apply it goes. *)
let drop ~kept_dir ~apply name =
  let dir = Filename.concat kept_dir name in
  let* bytes = File_tree.bytes dir in
  let* () = if apply then File_tree.remove dir else Ok () in
  Ok bytes

let count report name = function
  | Error e -> { report with errors = (name ^ ": " ^ e) :: report.errors }
  | Ok bytes ->
      { report with folders = report.folders + 1; bytes = report.bytes + bytes }

let none = { folders = 0; bytes = 0; errors = [] }

let clean ~runs_dir ~kept_dir ~ttl ~apply ~now_s names =
  List.sort compare names
  |> List.filter (is_kept_folder ~kept_dir)
  |> List.map (kept ~runs_dir ~kept_dir)
  |> P.kept_plan ttl ~now_s
  |> List.fold_left
       (fun report name -> count report name (drop ~kept_dir ~apply name))
       none

let run ~runs_dir ~kept_dir ~ttl ~apply ~now_s =
  match io (fun () -> Array.to_list (Sys.readdir kept_dir)) with
  | Error _ -> none
  | Ok names ->
      let report = clean ~runs_dir ~kept_dir ~ttl ~apply ~now_s names in
      { report with errors = List.rev report.errors }

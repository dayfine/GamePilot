let io f = Repo_io.File_io.result f
let ( let* ) = Result.bind
let default_dir () = Repo_io.Repo_files.data_dir "GAMEPILOT_KEPT" "kept"

let run_kept_dir ~kept_dir run_dir =
  Filename.concat kept_dir (Filename.basename run_dir)

let names dir =
  match io (fun () -> Sys.readdir dir) with
  | Ok names -> List.sort compare (Array.to_list names)
  | Error _ -> []

let saved ~kept_dir ~run = names (Filename.concat kept_dir run)

let write path bytes =
  Out_channel.with_open_bin path (fun out ->
      Out_channel.output_string out bytes)

let copy ~src ~dst =
  let part = dst ^ ".part" in
  let* bytes =
    io (fun () -> In_channel.with_open_bin src In_channel.input_all)
  in
  let* () = io (fun () -> write part bytes) in
  io (fun () -> Sys.rename part dst)

let remove_if_there path =
  if Sys.file_exists path then io (fun () -> Sys.remove path) else Ok ()

(* A second name for the same file. A rename onto another name of the file it
   names does nothing, so the temporary name is removed after it. *)
let link ~src ~dst =
  let part = dst ^ ".part" in
  let* () = remove_if_there part in
  let* () = io (fun () -> Unix.link src part) in
  let* () = io (fun () -> Sys.rename part dst) in
  remove_if_there part

(* A picture or state is written once, so the kept folder shares its bytes; a
   record may be written again, so it gets its own. A folder that cannot be
   linked from (another disk, a file system with no links) is copied. *)
let keep ~src ~dst name =
  if Runs_gc_policy.written_once name then
    match link ~src ~dst with Ok () -> Ok () | Error _ -> copy ~src ~dst
  else copy ~src ~dst

let save ~kept_dir ~run_dir files =
  let dir = run_kept_dir ~kept_dir run_dir in
  let copy_one acc name =
    let* () = acc in
    keep
      ~src:(Filename.concat run_dir name)
      ~dst:(Filename.concat dir name) name
  in
  if files = [] then Ok ()
  else
    let* () = Fresh_folder.make_all dir in
    List.fold_left copy_one (Ok ()) files

let save_run ~kept_dir ~run_dir =
  save ~kept_dir ~run_dir (Runs_gc_policy.kept_names (names run_dir))

(* "." names no run: the folder's real path does. *)
let named run_dir =
  Result.value ~default:run_dir (io (fun () -> Unix.realpath run_dir))

(* A run folder that is gone saves nothing more: its kept folder is pinned as
   it is. *)
let pin ~kept_dir ~run_dir ~why =
  let run_dir = named run_dir in
  let dir = run_kept_dir ~kept_dir run_dir in
  let* () =
    save ~kept_dir ~run_dir (Runs_gc_policy.pinned_names (names run_dir))
  in
  if Sys.file_exists dir then
    io (fun () ->
        write (Filename.concat dir Runs_gc_policy.pin_name) (why ^ "\n"))
  else Error ("nothing is kept of " ^ Filename.basename run_dir)

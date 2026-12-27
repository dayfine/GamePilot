let io f = Repo_io.File_io.result f
let ( let* ) = Result.bind

let rec fold_list f acc = function
  | [] -> Ok acc
  | x :: rest ->
      let* acc = f acc x in
      fold_list f acc rest

let entries dir =
  io (fun () -> Array.to_list (Sys.readdir dir))
  |> Result.map (List.map (Filename.concat dir))

let rec bytes path =
  let* st = io (fun () -> Unix.lstat path) in
  match st.st_kind with
  | S_DIR ->
      let* children = entries path in
      fold_list
        (fun sum child -> Result.map (( + ) sum) (bytes child))
        0 children
  | _ -> Ok st.st_size

let bytes_of paths =
  List.fold_left
    (fun sum path -> sum + Result.value ~default:0 (bytes path))
    0 paths

let newest_mtime dir =
  let* own = io (fun () -> (Unix.lstat dir).st_mtime) in
  let* children = entries dir in
  fold_list
    (fun newest child ->
      Result.map (Float.max newest) (io (fun () -> (Unix.lstat child).st_mtime)))
    own children

let last_write_s dir = Result.to_option (newest_mtime dir)

let is_dir path =
  match io (fun () -> (Unix.lstat path).st_kind) with
  | Ok S_DIR -> true
  | Ok _ | Error _ -> false

let keeping_mtime dir change =
  let* st = io (fun () -> Unix.stat dir) in
  let* () = change () in
  io (fun () -> Unix.utimes dir st.st_atime st.st_mtime)

let rec remove path =
  let* st = io (fun () -> Unix.lstat path) in
  match st.st_kind with
  | S_DIR ->
      let* children = entries path in
      let* () = fold_list (fun () child -> remove child) () children in
      io (fun () -> Sys.rmdir path)
  | _ -> io (fun () -> Sys.remove path)

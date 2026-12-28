module Files = Sv_walk_live.Point_map_files

let ( let* ) = Result.bind
let variable = "GAMEPILOT_SV_PLACE_MAPS"

let holds_a_set folder =
  Sys.file_exists (Filename.concat folder Files.index_file)

let sets_in folder =
  let* names = Repo_io.File_io.result (fun () -> Sys.readdir folder) in
  Array.to_list names |> List.sort String.compare
  |> List.map (Filename.concat folder)
  |> List.filter holds_a_set
  |> function
  | [] ->
      Error
        (Printf.sprintf "%s: no %s in it or in a folder in it." folder
           Files.index_file)
  | sets -> Ok sets

let read_set folder =
  Files.read folder
  |> Result.map_error (fun e -> Printf.sprintf "%s: %s" folder e)

(* A copy of a set is the same maps. *)
let each_once sets =
  List.fold_left
    (fun kept (set : Files.t) ->
      if List.exists (fun (k : Files.t) -> String.equal k.id set.id) kept then
        kept
      else kept @ [ set ])
    [] sets

let read_folder folder =
  let* sets = if holds_a_set folder then Ok [ folder ] else sets_in folder in
  Engine_expand.Table_decode.all_ok (List.map read_set sets)
  |> Result.map each_once

let read () =
  match Sys.getenv_opt variable with
  | None | Some "" -> Ok []
  | Some folder ->
      read_folder folder |> Result.map_error (fun e -> variable ^ ": " ^ e)

let of_checkpoint ~sets (held : Files.t list) checkpoint =
  match (List.assoc_opt checkpoint sets, held) with
  | Some set, _ ->
      List.find_opt (fun (m : Files.t) -> String.equal m.id set) held
  | None, [ only ] -> Some only
  | None, _ -> None

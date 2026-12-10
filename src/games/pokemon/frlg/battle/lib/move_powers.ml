type move = { power : int; effect_name : string; move_type : string option }
type t = (string * move) list

let move ~line slug power effect_name move_type =
  match int_of_string_opt power with
  | Some power -> Ok (Some (slug, { power; effect_name; move_type }))
  | None -> Error ("move power line " ^ line)

let entry line =
  match String.split_on_char ' ' line with
  | [ slug; power; effect_name ] -> move ~line slug power effect_name None
  | [ slug; power; effect_name; move_type ] ->
      move ~line slug power effect_name (Some move_type)
  | _ -> Error ("move power line " ^ line)

let parse_line line =
  if line = "" || line.[0] = '#' then Ok None else entry line

let add acc line =
  match (acc, parse_line (String.trim line)) with
  | Error e, _ | Ok _, Error e -> Error e
  | Ok moves, Ok (Some m) -> Ok (m :: moves)
  | Ok moves, Ok None -> Ok moves

let of_string text =
  List.fold_left add (Ok []) (String.split_on_char '\n' text)
  |> Result.map List.rev

let find t slug = List.assoc_opt slug t

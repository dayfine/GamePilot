type move = { power : int; effect_name : string }
type t = (string * move) list

let entry line =
  match String.split_on_char ' ' line with
  | [ slug; power; effect_name ] -> (
      match int_of_string_opt power with
      | Some power -> Ok (Some (slug, { power; effect_name }))
      | None -> Error ("move power line " ^ line))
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

type species = { catch_rate : int; types : string list }
type t = (string * species) list

let path = "src/games/pokemon/frlg/assets/species_battle.txt"

let entry line =
  match String.split_on_char ' ' line with
  | [ slug; rate; type1; type2 ] -> (
      match int_of_string_opt rate with
      | Some catch_rate ->
          let types = if type1 = type2 then [ type1 ] else [ type1; type2 ] in
          Ok (Some (slug, { catch_rate; types }))
      | None -> Error ("species line " ^ line))
  | _ -> Error ("species line " ^ line)

let parse_line line =
  if line = "" || line.[0] = '#' then Ok None else entry line

let add acc line =
  match (acc, parse_line (String.trim line)) with
  | Error e, _ | Ok _, Error e -> Error e
  | Ok all, Ok (Some s) -> Ok (s :: all)
  | Ok all, Ok None -> Ok all

let of_string text =
  List.fold_left add (Ok []) (String.split_on_char '\n' text)
  |> Result.map List.rev

let find t slug = List.assoc_opt slug t
let slugs t = List.map fst t

let embedded =
  match of_string Species_battle_data.text with Ok t -> t | Error _ -> []

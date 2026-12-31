(* Port of PokemonFRLG_EncountersDatabase.cpp. *)

module J = Json_field

type t = (string * (string * Wild_encounter.slot array) list) list

let ( let* ) = Result.bind

let slot j =
  let* fields = J.as_object "an encounter slot" j in
  let where = "an encounter slot: " in
  let* species = J.string ~where "species" fields in
  let* min_level = J.int ~where "minLevel" fields in
  let* max_level = J.int ~where "maxLevel" fields in
  Ok { Wild_encounter.species; min_level; max_level }

let location (name, v) =
  match v with
  | `List items ->
      let* slots = J.map_list slot items in
      Ok (name, Array.of_list slots)
  | _ -> Error ("location " ^ name ^ " is not an array")

let kind (name, v) =
  let* locations = J.as_object ("encounter type " ^ name) v in
  let* locations = J.map_list location locations in
  Ok (name, locations)

let of_json j =
  let* kinds = J.as_object "the encounter slots file" j in
  J.map_list kind kinds

let slots t ~kind ~location =
  Option.bind (List.assoc_opt kind t) (List.assoc_opt location)

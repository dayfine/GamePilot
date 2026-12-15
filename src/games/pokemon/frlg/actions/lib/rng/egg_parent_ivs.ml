(* The fork's PARENT_IVS rows, PokemonFRLG_EggRng.cpp (ParentIVsRow): each
   stat 0 to 31. *)

module J = Json_field

let ( let* ) = Result.bind
let max_iv = 31
let int_iv = function `Int v when 0 <= v && v <= max_iv -> Some v | _ -> None

let ivs_of = function
  | [ hp; attack; defense; spatk; spdef; speed ] ->
      Some
        { Frlg_rng.Pokemon_generation.hp; attack; defense; spatk; spdef; speed }
  | _ -> None

let of_values values =
  let ivs = List.filter_map int_iv values in
  if List.length ivs = List.length values then ivs_of ivs else None

let row ~where key args =
  let* v = J.list_opt ~where key args in
  match Option.map of_values v with
  | None -> Ok None
  | Some (Some ivs) -> Ok (Some ivs)
  | Some None ->
      J.error "%s%s is not [hp, atk, def, spa, spd, spe], each 0 to 31" where
        key

let decode ~where args =
  let* a = row ~where "parent_a_ivs" args in
  let* b = row ~where "parent_b_ivs" args in
  match (a, b) with
  | Some parent_a, Some parent_b ->
      Ok (Some { Frlg_rng.Egg_search.parent_a; parent_b })
  | None, None -> Ok None
  | _ -> J.error "%sparent_a_ivs and parent_b_ivs go together" where

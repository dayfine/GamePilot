module J = Json_field

type t = {
  picks : Pc_withdraw_steps.pick list;
  box : int option;
  from_living_dex : bool;
}

let ( let* ) = J.( let* )

let withdraw_holding ~where args : (Pc_withdraw_steps.holding, _) result =
  match J.find "holding" args with
  | None | Some (`String "nothing") -> Ok Nothing
  | Some (`String "anything") -> Ok Anything
  | Some _ -> J.error "%sholding is \"nothing\" or \"anything\"." where

let picks ~where args =
  let* holding = withdraw_holding ~where args in
  let of_species = Pc_withdraw_steps.of_species ~holding in
  match J.find "species" args with
  | None -> Ok [ { Pc_withdraw_steps.any with holding } ]
  | Some (`String s) -> Ok [ of_species s ]
  | Some species -> (
      let* species = J.strings (where ^ "species") species in
      match species with
      | [] -> J.error "%sspecies is empty: name one species or more." where
      | species -> Ok (List.map of_species species))

let total_boxes = Pc_box_walk.total_boxes

let box ~where args =
  if not (J.has "box" args) then Ok None
  else
    let* b = J.int ~where "box" args in
    if b < 1 || b > total_boxes then
      J.error "%sbox is %d, not 1..%d." where b total_boxes
    else Ok (Some b)

let of_args ~where args =
  let* picks = picks ~where args in
  let* box = box ~where args in
  let* from_living_dex =
    J.bool_or ~where ~default:false "from_living_dex" args
  in
  Ok { picks; box; from_living_dex }

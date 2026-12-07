module J = Json_field

let ( let* ) = J.( let* )

let withdraw_holding ~where args : (Pc_withdraw_steps.holding, _) result =
  match J.find "holding" args with
  | None | Some (`String "nothing") -> Ok Nothing
  | Some (`String "anything") -> Ok Anything
  | Some _ -> J.error "%sholding is \"nothing\" or \"anything\"." where

let of_args ~where args =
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

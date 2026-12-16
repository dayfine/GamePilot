module J = Json_field

type t = {
  picks : Pc_withdraw_steps.pick list;
  box : int option;
  from_living_dex : bool;
  slots : Living_dex_plan.slot list;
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

let slots_per_box = 30

let slot ~where fields : (Living_dex_plan.slot, _) result =
  let* box = J.int ~where "box" fields in
  let* pos = J.int ~where "pos" fields in
  if box < 1 || box > total_boxes then
    J.error "%sbox is %d, not 1..%d." where box total_boxes
  else if pos < 0 || pos >= slots_per_box then
    J.error "%spos is %d, not 0..%d (row-major, from 0)." where pos
      (slots_per_box - 1)
  else Ok { Living_dex_plan.box; pos }

let rec duplicate = function
  | [] -> None
  | (s : Living_dex_plan.slot) :: rest when List.mem s rest -> Some s
  | _ :: rest -> duplicate rest

(* ["from"]: a slot for each species named, all different; no ["box"] to walk
   from and no ["from_living_dex"], which only the walk reads. *)
let slots ~where args (picks : Pc_withdraw_steps.pick list) =
  let* slots = J.records ~where "from" args slot in
  let named = List.length (Pc_withdraw_steps.named picks) in
  match slots with
  | [] when J.has "from" args -> J.error "%sfrom is empty." where
  | [] -> Ok []
  | _ when J.has "box" args || J.has "from_living_dex" args ->
      J.error "%sfrom names each slot: no box or from_living_dex with it." where
  | _ when named <> List.length picks || named <> List.length slots ->
      J.error "%sfrom has %d slots for %d species: name one species a slot."
        where (List.length slots) named
  | _ -> (
      match duplicate slots with
      | Some s -> J.error "%sfrom names Box %d pos %d twice." where s.box s.pos
      | None -> Ok slots)

let of_args ~where args =
  let* picks = picks ~where args in
  let* box = box ~where args in
  let* from_living_dex =
    J.bool_or ~where ~default:false "from_living_dex" args
  in
  let* slots = slots ~where args picks in
  Ok { picks; box; from_living_dex; slots }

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

let box_option = "box"
let position_option = "position"

(* A slot the run's options name, its position 0..29 as a census counts it; a
   species' own living-dex slot is refused. *)
let spare_slot ~where species box position =
  let slot : Living_dex_plan.slot = { box; pos = position } in
  if
    Living_dex_plan.living_dex_slot (Text_data.species_names ()) species
    = Some slot
  then
    J.error "%sBox %d position %d is %s's living-dex slot: name a spare's."
      where box position species
  else Ok [ slot ]

(* ["spare_from_options"]: the slot the options name for the one species, or
   none, and the boxes are walked. *)
let option_slots ~options ~where args (picks : Pc_withdraw_steps.pick list) =
  let named = Pc_withdraw_steps.named picks in
  let number = Run_options.int options in
  match (named, number box_option, number position_option) with
  | _
    when List.exists
           (fun k -> J.has k args)
           [ "from"; "box"; "from_living_dex" ] ->
      J.error "%sspare_from_options takes no from, box or from_living_dex."
        where
  | [ _ ], None, None -> Ok []
  | [ species ], Some box, Some position ->
      spare_slot ~where species box position
  | [ _ ], _, _ ->
      J.error "%sgive --options %s and %s together." where box_option
        position_option
  | _ -> J.error "%sspare_from_options takes one species." where

let of_args ?(options = Run_options.none) ~where args =
  let* picks = picks ~where args in
  let* box = box ~where args in
  let* from_living_dex =
    J.bool_or ~where ~default:false "from_living_dex" args
  in
  let* by_options = J.bool_or ~where ~default:false "spare_from_options" args in
  let* slots =
    if by_options then option_slots ~options ~where args picks
    else slots ~where args picks
  in
  Ok { picks; box; from_living_dex; slots }

let pick_text (p : Pc_withdraw_steps.pick) =
  Option.value p.species ~default:"any Pokemon"
  ^ match p.holding with Nothing -> "" | Anything -> " (an item or none)"

let slot_text (s : Living_dex_plan.slot) =
  Printf.sprintf "Box %d pos %d" s.box s.pos

let describe w =
  let from =
    match (w.slots, w.box) with
    | _ :: _, _ ->
        " from " ^ String.concat ", " (List.map slot_text w.slots) ^ " (from 0)"
    | [], Some b -> Printf.sprintf " from Box %d on" b
    | [], None -> " from the boxes"
  in
  "withdraw "
  ^ String.concat ", " (List.map pick_text w.picks)
  ^ from
  ^ if w.from_living_dex then ", living-dex slots too" else ""

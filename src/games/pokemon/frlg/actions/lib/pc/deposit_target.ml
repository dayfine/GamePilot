module J = Json_field
module P = Living_dex_plan

type t = Slot of P.slot | Boxes of int list | Living_dex | Stage of string

let ( let* ) = Result.bind
let living_dex = "living_dex"
let living_dex_stage = "living_dex_stage"
let last_box = List.fold_left min Pc_box_walk.total_boxes P.reserved_boxes - 1

let in_range ~where box =
  if box < 1 || box > last_box then
    J.error "%sto's box is %d, not 1..%d." where box last_box
  else Ok box

let box_number ~where o = Result.bind (J.int ~where "box" o) (in_range ~where)

let box_item ~where = function
  | `Int box -> in_range ~where box
  | _ -> J.error "%sto's boxes is not a list of box numbers." where

(* Tried in the order given, so one named twice is a mistake. *)
let box_numbers ~where o =
  let* items = J.list_opt ~where "boxes" o in
  let* boxes = J.map_list (box_item ~where) (Option.value items ~default:[]) in
  if
    boxes = [] || List.length (List.sort_uniq compare boxes) < List.length boxes
  then J.error "%sto's boxes is empty or names a box twice." where
  else Ok boxes

let box_slot ~where o =
  let* box = box_number ~where o in
  let* pos = J.int ~where "pos" o in
  if pos < 0 || pos >= Pc_box_walk.box_slots then
    J.error "%sto's pos is %d, not 0..%d." where pos (Pc_box_walk.box_slots - 1)
  else Ok (Slot { box; pos })

let decode_to ~stage ~where = function
  | `String s when s = living_dex -> Ok Living_dex
  | `String s when s = living_dex_stage ->
      Ok (Option.fold ~none:Living_dex ~some:(fun s -> Stage s) stage)
  | `Assoc _ as j ->
      let* o = J.as_object where j in
      if J.has "pos" o then box_slot ~where o
      else if J.has "boxes" o then
        Result.map (fun boxes -> Boxes boxes) (box_numbers ~where o)
      else Result.map (fun box -> Boxes [ box ]) (box_number ~where o)
  | _ ->
      J.error "%sto is {\"box\", \"pos\"}, {\"box\"}, {\"boxes\"}, %S or %S."
        where living_dex living_dex_stage

let decode ?stage ~where ~members args =
  match J.find "to" args with
  | None -> Ok None
  | Some j -> (
      let* to_ = decode_to ~stage ~where j in
      match to_ with
      | (Slot _ | Living_dex | Stage _) when members <> 1 ->
          J.error "%sto stores one member, not %d." where members
      | _ -> Ok (Some to_))

let no_slot species =
  Pokemon_engine.Failure.cause ~repeats:true "no_living_dex_slot"
    (species
   ^ " has no living-dex slot (dex #1-#150, or an FRLG species past #151)")

let letter_unknown =
  Pokemon_engine.Failure.cause ~repeats:true "unown_letter_unknown"
    "each Unown letter has its own slot, and this one's letter is not known"

let for_stand_in ~open_stage = function
  | Living_dex | Stage _ ->
      Option.fold ~none:Living_dex ~some:(fun s -> Stage s) open_stage
  | (Slot _ | Boxes _) as to_ -> to_

type choice = { slot : P.slot; stage : string option }

let living_dex_choice names species =
  if species = Unown_slots.unown then Error letter_unknown
  else
    P.living_dex_slot names species
    |> Option.map (fun slot -> { slot; stage = Some species })
    |> Option.to_result ~none:(no_slot species)

let first_empty boxes =
  let boxes = String.concat ", then Box " (List.map string_of_int boxes) in
  Printf.sprintf "Box %s's first empty slot" boxes

let box_deposit boxes =
  Pokemon_engine.Failure.cause "box_deposit"
    (first_empty boxes ^ " is the game's choice, not a named slot")

let choice names species = function
  | Slot s -> Ok { slot = s; stage = None }
  | Boxes boxes -> Error (box_deposit boxes)
  | Stage stage -> living_dex_choice names stage
  | Living_dex -> living_dex_choice names species

let slot_text (s : P.slot) = Printf.sprintf "Box %d pos %d" s.box (s.pos + 1)

let choice_text c =
  match c.stage with
  | None -> slot_text c.slot
  | Some stage -> stage ^ "'s living-dex slot " ^ slot_text c.slot

let suffix = function
  | None -> ""
  | Some (Slot s) -> ", to " ^ slot_text s
  | Some (Boxes boxes) -> ", to " ^ first_empty boxes
  | Some Living_dex -> ", to its living-dex slot"
  | Some (Stage stage) -> ", to " ^ stage ^ "'s living-dex slot"

let exact_slot_failed (t : Pc_deposit_steps.target) where
    (cause : Pokemon_engine.Failure.cause) =
  {
    cause with
    detail =
      Printf.sprintf "%s not stored: %s (%s); no other box tried" t.species
        where cause.detail;
  }

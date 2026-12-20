module J = Json_field
module P = Living_dex_plan

type t =
  | Slot of P.slot
  | Box of int
  | Living_dex
  | Living_dex_if_free
  | Stage of string

let ( let* ) = Result.bind
let living_dex = "living_dex"
let living_dex_if_free = "living_dex_if_free"
let living_dex_stage = "living_dex_stage"
let last_box = List.fold_left min Pc_box_walk.total_boxes P.reserved_boxes - 1

let box_number ~where o =
  let* box = J.int ~where "box" o in
  if box < 1 || box > last_box then
    J.error "%sto's box is %d, not 1..%d." where box last_box
  else Ok box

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
  | `String s when s = living_dex_if_free -> Ok Living_dex_if_free
  | `Assoc _ as j ->
      let* o = J.as_object where j in
      if J.has "pos" o then box_slot ~where o
      else Result.map (fun box -> Box box) (box_number ~where o)
  | _ ->
      J.error "%sto is {\"box\", \"pos\"}, {\"box\"}, %S, %S or %S." where
        living_dex living_dex_if_free living_dex_stage

let decode ?stage ~where ~members args =
  match J.find "to" args with
  | None -> Ok None
  | Some j -> (
      let* to_ = decode_to ~stage ~where j in
      match to_ with
      | (Slot _ | Living_dex | Living_dex_if_free | Stage _) when members <> 1
        ->
          J.error "%sto stores one member, not %d." where members
      | _ -> Ok (Some to_))

let no_slot species =
  Pokemon_engine.Failure.cause ~repeats:true "no_living_dex_slot"
    (species
   ^ " has no living-dex slot (dex #1-#150, or an FRLG species past #151)")

type choice = { slot : P.slot; stage : string option }

let living_dex_choice names species =
  Option.map
    (fun slot -> { slot; stage = Some species })
    (P.living_dex_slot names species)

let box_deposit box =
  Pokemon_engine.Failure.cause "box_deposit"
    (Printf.sprintf
       "Box %d's first empty slot is the game's choice, not a named slot" box)

let choices names evolutions species = function
  | Slot s -> Ok [ { slot = s; stage = None } ]
  | Box box -> Error (box_deposit box)
  | Stage stage -> (
      match living_dex_choice names stage with
      | Some c -> Ok [ c ]
      | None -> Error (no_slot stage))
  | (Living_dex | Living_dex_if_free) as to_ -> (
      let later =
        if to_ = Living_dex_if_free then
          Living_dex_evolutions.later_stages evolutions species
        else []
      in
      match List.filter_map (living_dex_choice names) (species :: later) with
      | [] -> Error (no_slot species)
      | found -> Ok found)

let slot_text (s : P.slot) = Printf.sprintf "Box %d pos %d" s.box (s.pos + 1)

let choice_text c =
  match c.stage with
  | None -> slot_text c.slot
  | Some stage -> stage ^ "'s living-dex slot " ^ slot_text c.slot

let by_species (t : Pc_deposit_steps.target) =
  Pc_deposit_steps.by_species t.species

(* Nothing held (the slot read held, or the species has none): the same
   members. SHIFT refused: Party_to_box put the member back as the party's
   last, the one a deposit by species takes. *)
let fallback to_ targets (cause : Pokemon_engine.Failure.cause) =
  match (to_, cause.code) with
  | Living_dex_if_free, ("deposit_slot_occupied" | "no_living_dex_slot") ->
      Some targets
  | Living_dex_if_free, "move_slot_occupied" ->
      Some (List.map by_species targets)
  | _ -> None

let suffix = function
  | None -> ""
  | Some (Slot s) -> ", to " ^ slot_text s
  | Some (Box box) -> Printf.sprintf ", to Box %d's first empty slot" box
  | Some Living_dex -> ", to its living-dex slot"
  | Some Living_dex_if_free -> ", to its living-dex slot when free"
  | Some (Stage stage) -> ", to " ^ stage ^ "'s living-dex slot"

let exact_slot_failed (t : Pc_deposit_steps.target) where
    (cause : Pokemon_engine.Failure.cause) =
  {
    cause with
    detail =
      Printf.sprintf "%s not stored: %s (%s); no other box tried" t.species
        where cause.detail;
  }

module E = Box_census_steps
module J = Json_field

type slot = { box : int; pos : int }
type move = { from : slot; to_ : slot; species : string }

let compare_slot a b =
  let c = Int.compare a.box b.box in
  if c <> 0 then c else Int.compare a.pos b.pos

module Slot_map = Map.Make (struct
  type t = slot

  let compare = compare_slot
end)

let slots_per_box = Pc_box_walk.box_slots
let dex_max = 150
let dex_first_box = 8
let dex_box_count = 5
let holding_first_box = 1
let holding_box_count = 2
let intake_first_box = 4
let intake_box_count = 1
let spare_box = 3
let reserved_first_box = dex_first_box + dex_box_count
let reserved_box_count = 2
let box_range ~first ~count = List.init count (fun i -> first + i)
let dex_boxes = box_range ~first:dex_first_box ~count:dex_box_count
let holding_boxes = box_range ~first:holding_first_box ~count:holding_box_count
let intake_boxes = box_range ~first:intake_first_box ~count:intake_box_count
let later_boxes = Living_dex_later.boxes
let scratch_boxes = intake_boxes @ [ spare_box ]

let reserved_boxes =
  box_range ~first:reserved_first_box ~count:reserved_box_count

let ace_slot = { box = 3; pos = 0 }

let dex_slot n =
  {
    box = dex_first_box + ((n - 1) / slots_per_box);
    pos = (n - 1) mod slots_per_box;
  }

let species_dex (order : Frlg_text.Species_names.t) slug =
  let rec find i = function
    | [] -> None
    | _ when i > dex_max -> None
    | (s, _) :: _ when s = slug -> Some i
    | _ :: rest -> find (i + 1) rest
  in
  find 1 order

let living_dex_slot order species =
  match species_dex order species with
  | Some n -> Some (dex_slot n)
  | None ->
      let later =
        match Unown_slots.of_species species with
        | Some _ as s -> s
        | None -> Living_dex_later.slot species
      in
      Option.map (fun (box, pos) -> { box; pos }) later

let box_slots_of boxes =
  List.concat_map
    (fun box -> List.init slots_per_box (fun pos -> { box; pos }))
    boxes

(* An Unown stored by its letter: the census names no letter, so a move could
   put it in A's slot. *)
let is_stored_letter (e : E.entry) =
  e.species = Some Unown_slots.unown
  && Unown_slots.letter_at ~box:e.box ~pos:e.position <> None

let is_frozen (e : E.entry) =
  let slot = { box = e.box; pos = e.position } in
  slot = ace_slot || e.species = None
  || (e.species = Some "mr-mime" && e.shiny <> Some true)
  || is_stored_letter e

let entry_slot (e : E.entry) = { box = e.box; pos = e.position }
let shiny_matches sp (e : E.entry) = e.species = Some sp && e.shiny = Some true

let sort_by_slot entries =
  List.sort (fun a b -> compare_slot (entry_slot a) (entry_slot b)) entries

let pick_for_dex ~sorted ~claimed ~target sp =
  let at_target e = entry_slot e = target && shiny_matches sp e in
  let free_shiny e =
    shiny_matches sp e && not (Slot_map.mem (entry_slot e) claimed)
  in
  match List.find_opt at_target sorted with
  | Some _ as hit -> hit
  | None -> List.find_opt free_shiny sorted

let add_dex_pick (goals, claimed) target = function
  | None -> (goals, claimed)
  | Some e ->
      let src = entry_slot e in
      (Slot_map.add src target goals, Slot_map.add src () claimed)

let assign_one_dex ~frozen_slots ~sorted ~species_order (goals, claimed) (sp, _)
    =
  match living_dex_slot species_order sp with
  | None -> (goals, claimed)
  | Some target ->
      if Slot_map.mem target frozen_slots then (goals, claimed)
      else
        add_dex_pick (goals, claimed) target
          (pick_for_dex ~sorted ~claimed ~target sp)

let assign_dex ~frozen_slots ~species_order movable =
  let sorted = sort_by_slot movable in
  List.fold_left
    (assign_one_dex ~frozen_slots ~sorted ~species_order)
    (Slot_map.empty, Slot_map.empty)
    species_order

let keep_in_holding (goals, taken, to_place) e =
  let src = entry_slot e in
  if List.mem src.box holding_boxes && not (Slot_map.mem src taken) then
    (Slot_map.add src src goals, Slot_map.add src () taken, to_place)
  else (goals, taken, e :: to_place)

let rec place_holding goals free entries =
  match (entries, free) with
  | [], _ -> Ok goals
  | _ :: _, [] ->
      Error
        ( "no_room",
          "holding boxes (Boxes 1-2, 60 slots) are full; release or trade \
           extras first" )
  | e :: more, dst :: free_rest ->
      place_holding (Slot_map.add (entry_slot e) dst goals) free_rest more

let assign_holding ~frozen_slots ~goals ~claimed movable =
  let taken =
    Slot_map.fold (fun _ dst acc -> Slot_map.add dst () acc) goals frozen_slots
  in
  let rest =
    List.filter (fun e -> not (Slot_map.mem (entry_slot e) claimed)) movable
    |> sort_by_slot
  in
  let goals, taken, to_place =
    List.fold_left keep_in_holding (goals, taken, []) rest
  in
  let free =
    List.filter
      (fun s -> not (Slot_map.mem s taken))
      (box_slots_of holding_boxes)
  in
  place_holding goals free (List.rev to_place)

type item = { species : string; goal : slot }

let first_free occupied boxes =
  List.find_opt (fun s -> not (Slot_map.mem s occupied)) (box_slots_of boxes)

let occupied_of frozen_slots board =
  Slot_map.union
    (fun _ _ _ -> Some ())
    frozen_slots
    (Slot_map.map (fun _ -> ()) board)

let ready_move occupied board =
  Slot_map.bindings board
  |> List.find_opt (fun (cur, it) ->
         cur <> it.goal && not (Slot_map.mem it.goal occupied))

let stuck_item board =
  Slot_map.bindings board |> List.find_opt (fun (cur, it) -> cur <> it.goal)

let step_board board cur it dst =
  let board' = Slot_map.remove cur board |> Slot_map.add dst it in
  let mv = { from = cur; to_ = dst; species = it.species } in
  (board', mv)

let break_cycle occupied board =
  match stuck_item board with
  | None -> Ok None
  | Some (cur, it) -> (
      match first_free occupied scratch_boxes with
      | None -> Error ("no_room", "Boxes 3-4: no free slot for a cycle")
      | Some scratch -> Ok (Some (step_board board cur it scratch)))

let rec emit_loop ~frozen_slots acc board =
  let occupied = occupied_of frozen_slots board in
  match ready_move occupied board with
  | Some (cur, it) ->
      let board', mv = step_board board cur it it.goal in
      emit_loop ~frozen_slots (mv :: acc) board'
  | None -> (
      match break_cycle occupied board with
      | Error _ as err -> err
      | Ok None -> Ok (List.rev acc)
      | Ok (Some (board', mv)) -> emit_loop ~frozen_slots (mv :: acc) board')

let build_board movable goals =
  List.fold_left
    (fun acc (e : E.entry) ->
      let src = entry_slot e in
      match (Slot_map.find_opt src goals, e.species) with
      | Some goal, Some species -> Slot_map.add src { species; goal } acc
      | _ -> acc)
    Slot_map.empty movable

(* A shiny in the living-dex slot of the species its trade evolution makes
   (a Kadabra in Alakazam's): a copy stored there to wait for the trade. *)
let waits ~species_order ~trades (e : E.entry) =
  match e.species with
  | Some sp when e.shiny = Some true ->
      List.exists
        (fun (from, into) ->
          from = sp && living_dex_slot species_order into = Some (entry_slot e))
        trades
  | _ -> false

let plan ~species_order ~trades entries =
  let boxed = List.filter (fun (e : E.entry) -> e.box >= 1) entries in
  let frozen, movable =
    List.partition
      (fun e -> is_frozen e || waits ~species_order ~trades e)
      boxed
  in
  let frozen_slots =
    List.fold_left
      (fun acc e -> Slot_map.add (entry_slot e) () acc)
      (Slot_map.singleton ace_slot ())
      frozen
  in
  let goals, claimed = assign_dex ~frozen_slots ~species_order movable in
  match assign_holding ~frozen_slots ~goals ~claimed movable with
  | Error _ as err -> err
  | Ok goals ->
      let board = build_board movable goals in
      emit_loop ~frozen_slots [] board

let apply_one (mv : move) (e : E.entry) =
  if e.box = mv.from.box && e.position = mv.from.pos then
    { e with box = mv.to_.box; position = mv.to_.pos }
  else e

let apply_moves moves entries =
  List.fold_left (fun acc mv -> List.map (apply_one mv) acc) entries moves

let intake_box entries =
  let occupied =
    List.fold_left
      (fun acc (e : E.entry) ->
        if e.box >= 1 then Slot_map.add (entry_slot e) () acc else acc)
      Slot_map.empty entries
  in
  Option.map (fun s -> s.box) (first_free occupied intake_boxes)

let slot_to_json s = `List [ `Int s.box; `Int s.pos ]

let slot_of_json ~where = function
  | `List [ `Int box; `Int pos ]
    when box >= 1
         && box <= Pc_box_walk.total_boxes
         && pos >= 0 && pos < slots_per_box ->
      Ok { box; pos }
  | _ -> J.error "%sexpected [box (1..14), pos (0..29)]" where

let move_to_json mv =
  `Assoc
    [
      ("from", slot_to_json mv.from);
      ("to", slot_to_json mv.to_);
      ("species", `String mv.species);
    ]

let require_field ~where key fields =
  match J.find key fields with
  | Some v -> Ok v
  | None -> J.error "%smissing %S" where key

let move_of_json ~where json =
  let ( let* ) = Result.bind in
  let* fields = J.as_object where json in
  let* from_j = require_field ~where "from" fields in
  let* from = slot_of_json ~where:(where ^ "from: ") from_j in
  let* to_j = require_field ~where "to" fields in
  let* to_ = slot_of_json ~where:(where ^ "to: ") to_j in
  let* species = J.string ~where "species" fields in
  Ok { from; to_; species }

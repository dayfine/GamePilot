module M = Move_pokemon
module P = Living_dex_plan

let ( let* ) = Result.bind

let fail ?repeats code detail =
  Error (Pokemon_engine.Failure.cause ?repeats code detail)

let party_slots = 6
let species_reads = 2

let rec read_species (steps : M.game_steps) tries =
  match steps.read_species () with
  | Some _ as s -> s
  | None when tries > 1 -> read_species steps (tries - 1)
  | None -> None

let repeat_press (steps : M.game_steps) n btn =
  for _ = 1 to max 0 n do
    steps.press btn
  done

let slot_str (s : P.slot) = Printf.sprintf "Box %d pos %d" s.box (s.pos + 1)

(* Back to the box title, then out of the PC. *)
let leave_from (steps : M.game_steps) (s : P.slot) =
  let* () = M.from_pos_to_title steps ~box:s.box s.pos in
  steps.close ();
  Ok ()

(* With the hand on the target slot: PKMN DATA names nothing. *)
let check_empty steps (to_ : P.slot) =
  match read_species steps species_reads with
  | None -> Ok ()
  | Some held ->
      let* () = leave_from steps to_ in
      fail ~repeats:true "deposit_slot_occupied"
        (Printf.sprintf "%s holds %s" (slot_str to_) held)

(* With the hand on party slot 1: UP wraps to CANCEL, then slots 6, 5, ... The
   last member of the species, as the PC's DEPOSIT picks it. *)
let find_last (steps : M.game_steps) species =
  steps.press Wire.Up;
  let rec go slot =
    if slot = 0 then None
    else (
      steps.press Wire.Up;
      if read_species steps species_reads = Some species then Some slot
      else go (slot - 1))
  in
  go party_slots

let to_slot (steps : M.game_steps) species slot =
  repeat_press steps (slot - 1) Wire.Down;
  let where = Printf.sprintf "party slot %d" slot in
  let* () =
    M.expect_species steps ~cause:"move_species_mismatch" ~where species
  in
  Ok slot

(* Nothing held, the hand on slot 1: B hides the party, the hand on position
   0, UP to the title, and out. *)
let not_in_party (steps : M.game_steps) species =
  steps.press Wire.B;
  steps.press Wire.Up;
  steps.close ();
  fail ~repeats:true "no_member" (species ^ " is not in the party")

let to_member (steps : M.game_steps) (t : Pc_deposit_steps.target) =
  match t.slot with
  | Some slot -> to_slot steps t.species slot
  | None -> (
      match find_last steps t.species with
      | Some slot -> Ok slot
      | None -> not_in_party steps t.species)

(* Party hidden: the hand is on the box's position 0 (pret
   Task_HidePartyPokemon, the saved position cleared on showing the party). *)
let from_first_to_pos (steps : M.game_steps) (to_ : P.slot) =
  M.hand_to steps ~box:to_.box ~from:(Box_hand.Slot 0)
    ~to_:(Box_hand.Slot to_.pos)

let place ~log (steps : M.game_steps) species (to_ : P.slot) =
  let where = slot_str to_ in
  steps.press Wire.B;
  let* () = from_first_to_pos steps to_ in
  steps.press Wire.A;
  let* () = M.expect_place_menu steps ~where in
  steps.press Wire.A;
  let* () =
    M.expect_species steps ~cause:"move_place_unconfirmed" ~where species
  in
  let* () = leave_from steps to_ in
  log (Printf.sprintf "PC move: %s party -> %s." species where);
  Ok ()

let run ~log (steps : M.game_steps) (t : Pc_deposit_steps.target) (to_ : P.slot)
    =
  steps.open_move_pokemon ();
  steps.press Wire.Up;
  let* () = M.find_box1 steps (Pc_box_walk.total_boxes - 1) in
  M.scroll_title steps ~from:1 ~to_:to_.box;
  let* () = M.from_title_to_pos steps ~box:to_.box to_.pos in
  let* () = check_empty steps to_ in
  let* () = M.from_pos_to_title steps ~box:to_.box to_.pos in
  (* UP from the title: PARTY POKéMON; A shows the party, hand on slot 1. *)
  steps.press Wire.Up;
  steps.press Wire.A;
  let* slot = to_member steps t in
  steps.press Wire.A;
  let* () =
    M.expect_grab_menu steps ~where:(Printf.sprintf "party slot %d" slot)
  in
  steps.press Wire.A;
  let* () = place ~log steps t.species to_ in
  Ok slot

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

(* PKMN DATA reads this species ({!M.expect_species}). An egg may read as
   nothing in MOVE POKéMON: its slot comes from the party as read, and the
   menu's MOVE or PLACE shows a Pokémon is there, so only another species
   fails. *)
let expect_member (steps : M.game_steps) ~cause ~where species =
  if species <> Party_species.egg then
    M.expect_species steps ~cause ~where species
  else
    match read_species steps species_reads with
    | None -> Ok ()
    | Some got when got = species -> Ok ()
    | Some got ->
        fail cause (Printf.sprintf "%s: expected %s, read %s" where species got)

let to_slot (steps : M.game_steps) species slot =
  repeat_press steps (slot - 1) Wire.Down;
  let where = Printf.sprintf "party slot %d" slot in
  let* () = expect_member steps ~cause:"move_species_mismatch" ~where species in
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

(* Holding the member, the party shown, the hand on [slot]: A on each slot
   until the menu offers PLACE. PKMN DATA shows the held member, not the slot
   (pret TrySetDisplayMonData), so only the menu tells an empty slot. *)
let rec to_free_party_slot (steps : M.game_steps) slot =
  steps.press Wire.A;
  let where = Printf.sprintf "party slot %d" slot in
  match M.expect_place_menu steps ~where with
  | Ok () -> Ok slot
  | Error { code = "move_slot_occupied"; _ } when slot < party_slots ->
      steps.press Wire.Down;
      to_free_party_slot steps (slot + 1)
  | Error { code = "move_slot_occupied"; _ } ->
      fail "party_return_failed" "no party slot offered PLACE"
  | Error _ as e -> e

(* SHIFT refused on [to_], the slot PKMN DATA read as empty: the member goes
   back to the party and the PC closes, so the caller can store it another
   way. pret's HidePartyMenu compacted the party when it hid, so the first
   empty slot is after the last member: the member is the party's last. *)
let return_to_party ~log (steps : M.game_steps) species (to_ : P.slot)
    (refused : Pokemon_engine.Failure.cause) =
  let* () = M.from_pos_to_title steps ~box:to_.box to_.pos in
  steps.press Wire.Up;
  steps.press Wire.A;
  let* slot = to_free_party_slot steps 1 in
  steps.press Wire.A;
  let where = Printf.sprintf "party slot %d" slot in
  let* () =
    expect_member steps ~cause:"move_place_unconfirmed" ~where species
  in
  steps.press Wire.B;
  steps.press Wire.Up;
  steps.close ();
  log (Printf.sprintf "PC move: %s back to %s." species where);
  Error { refused with detail = refused.detail ^ "; back in " ^ where }

let place ~log (steps : M.game_steps) species (to_ : P.slot) =
  let where = slot_str to_ in
  steps.press Wire.B;
  let* () = from_first_to_pos steps to_ in
  steps.press Wire.A;
  let* () =
    match M.expect_place_menu steps ~where with
    | Error ({ code = "move_slot_occupied"; _ } as refused) ->
        return_to_party ~log steps species to_ refused
    | placeable -> placeable
  in
  steps.press Wire.A;
  let* () =
    expect_member steps ~cause:"move_place_unconfirmed" ~where species
  in
  let* () = leave_from steps to_ in
  log (Printf.sprintf "PC move: %s party -> %s." species where);
  Ok ()

type last_box = int option ref

(* Box 1 the shorter way from the box the PC was left on, its mark checked
   (Move_pokemon.shows_box1); None when it is not there. *)
let revisit_box1 (steps : M.game_steps) last_box =
  Option.bind last_box (fun from ->
      M.scroll_title steps ~from ~to_:1;
      if M.shows_box1 steps then Some 1 else None)

(* The box shown, all 14 looked at. *)
let search_boxes steps =
  let total = Pc_box_walk.total_boxes in
  Result.map
    (fun turns -> ((total - turns) mod total) + 1)
    (M.find_named_box1 steps)

let open_at_box ~(last_box : last_box) (steps : M.game_steps) box =
  steps.open_move_pokemon ();
  steps.press Wire.Up;
  let shown =
    match revisit_box1 steps !last_box with
    | Some box1 -> Ok box1
    | None -> search_boxes steps
  in
  last_box := Option.map (Fun.const box) (Result.to_option shown);
  match shown with
  | Ok from -> Ok (M.scroll_title steps ~from ~to_:box)
  | Error _ as e ->
      steps.close ();
      e

let run ~log ~last_box (steps : M.game_steps) (t : Pc_deposit_steps.target)
    (to_ : P.slot) =
  let* () = open_at_box ~last_box steps to_.box in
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

(* The pick-up in MOVE POKéMON that Box_to_party repeats: MOVE on the slot,
   the hand carried to the party panel, PLACE in its first free slot. *)

module M = Move_pokemon

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let party_slots = Party_to_box.party_slots
let species_reads = 2
let slot_str box pos = Printf.sprintf "Box %d pos %d" box (pos + 1)

let read_species steps =
  let rec go tries =
    match steps.M.read_species () with
    | Some _ as s -> s
    | None when tries > 1 -> go (tries - 1)
    | None -> None
  in
  go species_reads

(* With the hand on party slot 1, the last [n] slots (UP wraps to CANCEL,
   then 6, 5, ...) read empty. *)
let party_has_room (steps : M.game_steps) n =
  steps.press Wire.Up;
  let rec go slot left =
    if left = 0 then true
    else (
      steps.press Wire.Up;
      read_species steps = None && go (slot - 1) (left - 1))
  in
  go party_slots n

(* From the box title: the party shown (UP to PARTY POKéMON, A), its last
   slots read, then hidden again (B puts the hand on position 0) and the hand
   back on the title. *)
let check_room (steps : M.game_steps) n =
  steps.press Wire.Up;
  steps.press Wire.A;
  let room = party_has_room steps n in
  steps.press Wire.B;
  steps.press Wire.Up;
  if room then Ok ()
  else (
    steps.close ();
    fail "party_full" (Printf.sprintf "the party has no room for %d more" n))

(* Holding the Pokémon, from its slot: to the party panel, into its first
   free slot (Party_to_box.to_free_party_slot), checked, the party hidden. The
   hand ends on the box's position 0. *)
let to_party ~log (steps : M.game_steps) ~box ~pos species =
  let* () = M.from_pos_to_title steps ~box pos in
  steps.press Wire.Up;
  steps.press Wire.A;
  let* slot = Party_to_box.to_free_party_slot steps 1 in
  steps.press Wire.A;
  let where = Printf.sprintf "party slot %d" slot in
  let* () =
    M.expect_species steps ~cause:"move_place_unconfirmed" ~where species
  in
  steps.press Wire.B;
  log (Printf.sprintf "PC move: %s %s -> party." species (slot_str box pos));
  Ok ()

let grab ~log (steps : M.game_steps) ~box ~pos species =
  steps.press Wire.A;
  let* () = M.expect_grab_menu steps ~where:(slot_str box pos) in
  steps.press Wire.A;
  to_party ~log steps ~box ~pos species

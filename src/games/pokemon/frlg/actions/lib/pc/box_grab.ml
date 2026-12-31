(* The pick-up in MOVE POKéMON that Box_to_party repeats: MOVE on the slot,
   the hand carried to the party panel, PLACE in its first free slot. *)

module M = Move_pokemon

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let party_slots = Party_to_box.party_slots
let read_species = M.read_species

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

let grab ~log (steps : M.game_steps) ~box ~pos species =
  let where = M.slot_label { Living_dex_plan.box; pos } in
  steps.press Wire.A;
  let* () = M.expect_grab_menu steps ~where in
  steps.press Wire.A;
  let* _ = Party_to_box.place_in_party steps ~box ~pos species in
  log (Printf.sprintf "PC move: %s %s -> party." species where);
  Ok ()

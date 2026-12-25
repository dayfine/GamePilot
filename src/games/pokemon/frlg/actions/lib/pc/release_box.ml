module C = Release_check
module M = Move_pokemon

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)

(* What was read, else this failure. *)
let or_fail code detail =
  Option.to_result ~none:(Pokemon_engine.Failure.cause code detail)

(* Looks for "X was released.", which waits for the Pokémon to shrink away. *)
let release_looks = 20

(* UP presses, or looks, for YES. *)
let answer_tries = 6
let slot_text box pos = Printf.sprintf "Box %d pos %d" box (pos + 1)
let when_ holds = if holds then Some () else None

(* The hand on this box's title: a press missed on the way can have turned the
   box, or left the hand on a slot. *)
let on_title (steps : C.game_steps) box =
  let named () =
    when_
      (steps.panel_occupied () = Some false
      && List.mem box (steps.title_boxes ()))
  in
  C.until steps ~looks:C.menu_looks named
  |> or_fail "release_wrong_box"
       (Printf.sprintf
          "the hand is not on the title of Box %d (named BOX%d, or as frlg.ace \
           names it)"
          box box)

(* START does nothing on the title, so the second makes up for one missed. *)
let to_title (steps : C.game_steps) box =
  steps.box.move.press Wire.Start;
  steps.box.move.press Wire.Start;
  on_title steps box

(* The occupied slots, in the walk's order, with the hand on the title. *)
let occupied (steps : C.game_steps) box =
  match Box_to_party.settled_grid steps.box with
  | None -> fail "release_unread" (Printf.sprintf "Box %d's slots" box)
  | Some grid ->
      Ok
        (Box_census_route.targets ~grid:(Some grid) ~hand:Box_census_route.Title)

(* From the title read as this box's to [pos], where a Pokémon must show; once
   more when none does. LEFT and RIGHT come last on the way, so if a missed
   press lets them turn the box the hand is left on the title, where none
   shows: a Pokémon shown is in this box. *)
let hand_onto (steps : C.game_steps) ~box pos =
  let go () =
    let* () = to_title steps box in
    let* () = M.from_title_to_pos steps.box.move ~box pos in
    let shown () = when_ (steps.panel_occupied () = Some true) in
    Ok (C.until steps ~looks:C.menu_looks shown)
  in
  let* first = go () in
  let* found = if first = None then go () else Ok first in
  or_fail "release_hand_lost"
    (slot_text box pos ^ ": no Pokémon shows there")
    found

(* The cursor on YES, the question still up. *)
let to_yes (steps : C.game_steps) ~where species =
  let rec go left =
    match steps.read_answer () with
    | Some Yes when steps.read_message species = Some Question -> Ok ()
    | _ when left = 0 ->
        fail "release_question_unread" (where ^ ": YES never read chosen")
    | Some No ->
        steps.box.move.press Wire.Up;
        go (left - 1)
    | Some Yes | None ->
        steps.wait ();
        go (left - 1)
  in
  go answer_tries

let ask (steps : C.game_steps) ~where species =
  let* () = C.open_menu steps ~where species in
  let* () = C.to_label steps ~where "RELEASE" in
  let still () = steps.menu_label () = Some "RELEASE" in
  let asked () = when_ (steps.read_message species = Some Question) in
  match C.press_to steps Wire.A ~looks:C.menu_looks ~still asked with
  | Some () -> to_yes steps ~where species
  | None ->
      fail "release_question_unread" (where ^ ": no \"Release this POKéMON?\"")

(* A on [shown] until [read] holds. *)
let answer_to (steps : C.game_steps) species shown ~looks read =
  let still () =
    steps.read_message species = Some shown
    && (shown <> C.Question || steps.read_answer () = Some Yes)
  in
  C.press_to steps Wire.A ~looks ~still read

(* A Pokémon the game keeps is said released, then shows in PKMN DATA again
   with no "Bye-bye". *)
let not_gone (steps : C.game_steps) ~where species =
  if steps.panel_occupied () = Some true then
    Pokemon_engine.Failure.cause ~repeats:true "release_came_back"
      (Printf.sprintf "%s: the %s came back; does it alone know Surf?" where
         species)
  else
    Pokemon_engine.Failure.cause "release_unconfirmed"
      (Printf.sprintf "%s: no \"Bye-bye\" for the %s" where species)

let release (steps : C.game_steps) ~where species =
  let* () = ask steps ~where species in
  let says m () = when_ (steps.read_message species = Some m) in
  let answer = answer_to steps species in
  let gone () =
    let silent = steps.read_message species = None in
    when_ (silent && steps.panel_occupied () = Some false)
  in
  let unconfirmed why = or_fail "release_unconfirmed" (where ^ ": " ^ why) in
  let* () =
    answer C.Question ~looks:release_looks (says C.Released)
    |> unconfirmed ("no \"was released\" for the " ^ species)
  in
  let* () =
    match answer C.Released ~looks:C.menu_looks (says C.Bye_bye) with
    | Some () -> Ok ()
    | None -> Error (not_gone steps ~where species)
  in
  answer C.Bye_bye ~looks:C.menu_looks gone
  |> unconfirmed "the slot is not empty"

(* [visit] on each slot in turn. *)
let rec each_slot steps ~box visit = function
  | [] -> Ok ()
  | pos :: rest ->
      let* () = hand_onto steps ~box pos in
      let* () = visit (slot_text box pos) in
      each_slot steps ~box visit rest

let check_all ~log steps (args : Release_box_args.t) slots =
  each_slot steps ~box:args.box
    (fun where ->
      let* species = C.check steps ~throwaway:args.throwaway ~where in
      log (Printf.sprintf "Release: %s: %s may go." where species);
      Ok ())
    slots

(* Checked again with no move of the hand before its release: a hand press
   missed between two full slots shows nowhere, so {!check_all} can have looked
   at one slot twice and at another not at all. *)
let release_all ~log steps (args : Release_box_args.t) slots =
  each_slot steps ~box:args.box
    (fun where ->
      let* species = C.check steps ~throwaway:args.throwaway ~where in
      let* () = release steps ~where species in
      log (Printf.sprintf "Release: %s: %s released." where species);
      Ok ())
    slots

let verify_empty (steps : C.game_steps) box =
  let* () = to_title steps box in
  let* left = occupied steps box in
  if left = [] then Ok ()
  else
    fail "release_box_not_empty"
      ("still held: " ^ String.concat ", " (List.map (slot_text box) left))

let empty_box ~log (steps : C.game_steps) (args : Release_box_args.t) =
  let move = steps.box.move and box = args.box in
  let* () = M.find_box1 move (Pc_box_walk.total_boxes - 1) in
  M.scroll_title move ~from:1 ~to_:box;
  let* () = on_title steps box in
  let* slots = occupied steps box in
  let count = List.length slots in
  log (Printf.sprintf "Release: Box %d holds %d Pokemon." box count);
  if slots = [] then Ok ()
  else
    let* () = check_all ~log steps args slots in
    let* () = release_all ~log steps args (List.rev slots) in
    let* () = verify_empty steps box in
    log (Printf.sprintf "Release: Box %d empty, %d released." box count);
    Ok ()

(* The PC's own way out cannot tell a summary from the overworld. *)
let close (steps : C.game_steps) =
  let closed () = when_ (steps.read_summary () = None) in
  if closed () = None then
    ignore
      (C.press_to steps Wire.B ~looks:C.menu_looks
         ~still:(fun () -> true)
         closed);
  steps.box.move.close ()

let run ~log (steps : C.game_steps) args =
  steps.box.move.open_move_pokemon ();
  steps.box.move.press Wire.Up;
  let result = empty_box ~log steps args in
  (* Said here too: a PC that does not close fails with its own cause. *)
  Result.iter_error
    (fun c ->
      log ("Release: stopped: " ^ Pokemon_engine.Failure.cause_to_string c))
    result;
  close steps;
  result

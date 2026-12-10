(* The surf_legs action: its args, the turns and holds of a crossing, and a leg
   held to its wall on a scripted screen. The fakes: [fake_game_steps] stands
   in for the console's turn tap and hold to a wall, noting each call and
   failing the holds it is told to; the scripted screen (Scripted_screen)
   stands in for the console's frames, and [flee] for running from a wild
   battle (it counts the flees and puts the overworld back). *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld
module S = Frlg_overworld_fixtures.Scripted_screen
module D = Grid_geometry.Direction

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let leg direction tiles = { Water_legs.direction; tiles }

let power_plant_json =
  {|{"legs": [{"direction": "south", "tiles": 45}, {"direction": "west", "tiles": 17},
     {"direction": "north", "tiles": 8}, {"direction": "north", "tiles": 5}]}|}

let power_plant =
  [ leg D.South 45; leg D.West 17; leg D.North 8; leg D.North 5 ]

let code_is code =
  is_error_and_holds
    (field (fun (c : Pokemon_engine.Failure.cause) -> c.code) (equal_to code))

let test_decodes_legs _ =
  assert_that
    (Surf_legs.legs_of_args (args power_plant_json))
    (is_ok_and_holds (equal_to power_plant))

let test_no_legs_refused _ =
  assert_that
    (Surf_legs.legs_of_args (args {|{"legs": []}|}))
    (code_is "bad_args")

let test_legs_left_out_refused _ =
  assert_that (Surf_legs.legs_of_args (args {|{}|})) (code_is "bad_args")

let test_zero_tiles_refused _ =
  assert_that
    (Surf_legs.legs_of_args
       (args {|{"legs": [{"direction": "south", "tiles": 0}]}|}))
    (code_is "bad_args")

let test_no_direction_refused _ =
  assert_that
    (Surf_legs.legs_of_args (args {|{"legs": [{"tiles": 3}]}|}))
    (code_is "bad_args")

type step = Turn of D.t | Hold of Water_legs.leg

let fake_game_steps ?(fails = []) steps : Surf_legs.game_steps =
  let note s = steps := s :: !steps in
  {
    turn = (fun d -> note (Turn d));
    hold_to_wall =
      (fun l ->
        note (Hold l);
        if List.mem l fails then
          Error (Pokemon_engine.Failure.cause "interrupted" "held too often")
        else Ok ());
  }

let crossed ?fails ~facing legs =
  let steps = ref [] in
  let outcome =
    Surf_legs.cross ~log:ignore (fake_game_steps ?fails steps) ~facing legs
  in
  (outcome, List.rev !steps)

let test_turns_before_each_new_way _ =
  assert_that
    (snd (crossed ~facing:(Some D.East) power_plant))
    (equal_to
       [
         Turn D.South;
         Hold (leg D.South 45);
         Turn D.West;
         Hold (leg D.West 17);
         Turn D.North;
         Hold (leg D.North 8);
         Hold (leg D.North 5);
       ])

let test_crossing_passes _ =
  assert_that (fst (crossed ~facing:(Some D.East) power_plant)) is_ok

let test_no_turn_when_facing _ =
  assert_that
    (snd (crossed ~facing:(Some D.South) [ leg D.South 45 ]))
    (equal_to [ Hold (leg D.South 45) ])

let test_turn_when_facing_unknown _ =
  assert_that
    (snd (crossed ~facing:None [ leg D.South 45 ]))
    (equal_to [ Turn D.South; Hold (leg D.South 45) ])

let test_failed_leg_stops _ =
  assert_that
    (snd (crossed ~fails:[ leg D.West 17 ] ~facing:(Some D.South) power_plant))
    (equal_to [ Hold (leg D.South 45); Turn D.West; Hold (leg D.West 17) ])

let test_failed_leg_fails _ =
  assert_that
    (fst (crossed ~fails:[ leg D.West 17 ] ~facing:(Some D.South) power_plant))
    (code_is "interrupted")

let mgba = Frlg_overworld.Walk_interrupts.delays ~console:false
let console = Frlg_overworld.Walk_interrupts.delays ~console:true

(* The crossing's walker times a wild battle's flash and a message back by
   the delays it is given: on the Switch, the console's. *)
let test_console_delays _ =
  let walker =
    Water_legs.walker ~delays:console ~flee:(fun () -> Ok ()) ~log:ignore
  in
  assert_that
    (List.map
       (fun (i : Grid_walker.Leg_interrupt.t) -> (i.name, i.detection_delay_ms))
       walker.interrupts)
    (equal_to
       [
         ("a wild battle", console.flash_ms);
         ( "a wild battle (seen late)",
           Frlg_overworld.Walk_interrupts.late_wild_battle_delay_ms );
         ("a message", console.message_ms);
       ])

(* One leg held on a screen that [react]s to the presses: the outcome, the
   flees, and each press's buttons and hold. *)
let held ?react l =
  let screen = S.create ?react () in
  let fled = ref 0 in
  let flee () =
    incr fled;
    screen.S.shows <- [ (screen.S.clock_ms, S.Overworld) ];
    Ok ()
  in
  let outcome =
    S.run screen (fun () ->
        Water_legs.hold_to_wall ~delays:mgba ~flee ~log:ignore l)
  in
  let presses =
    List.map (fun (p : S.press) -> (p.buttons, p.hold_ms)) screen.S.presses
    |> List.rev
  in
  (outcome, !fled, presses)

(* A wild battle's flash a second into the first hold, then its screen. *)
let battle_in_first_hold screen (p : S.press) =
  if S.holds_dpad p && p.index = 0 then (
    S.show screen ~at_ms:(p.at_ms + 1000) S.Flash;
    S.show screen ~at_ms:(p.at_ms + 1060) S.Overworld;
    S.show screen ~at_ms:(p.at_ms + 2000) S.Battle)

(* 47 walking tiles of 267 ms: two past the leg's 45. *)
let hold_45 = ([ Wire.Down ], 12549)

let test_hold_two_tiles_past _ =
  let _, _, presses = held (leg D.South 45) in
  assert_that presses (equal_to [ hold_45 ])

let test_plain_hold_passes _ =
  let outcome, _, _ = held (leg D.South 45) in
  assert_that outcome is_ok

let test_battle_fled _ =
  let _, fled, _ = held ~react:battle_in_first_hold (leg D.South 45) in
  assert_that fled (equal_to 1)

let test_battle_hold_again _ =
  let _, _, presses = held ~react:battle_in_first_hold (leg D.South 45) in
  assert_that presses (equal_to [ hold_45; hold_45 ])

let test_battle_passes _ =
  let outcome, _, _ = held ~react:battle_in_first_hold (leg D.South 45) in
  assert_that outcome is_ok

let () =
  run_test_tt_main
    ("surf_legs"
    >::: [
           "the Power Plant's legs decode" >:: test_decodes_legs;
           "no legs: refused" >:: test_no_legs_refused;
           "legs left out: refused" >:: test_legs_left_out_refused;
           "a leg of no tiles: refused" >:: test_zero_tiles_refused;
           "a leg with no direction: refused" >:: test_no_direction_refused;
           "facing east off the shore: a turn before each new way"
           >:: test_turns_before_each_new_way;
           "the crossing passes" >:: test_crossing_passes;
           "facing the first leg's way: no turn" >:: test_no_turn_when_facing;
           "the facing not known: a turn first"
           >:: test_turn_when_facing_unknown;
           "a leg that fails stops the crossing" >:: test_failed_leg_stops;
           "a leg that fails fails the crossing" >:: test_failed_leg_fails;
           "the console's delays time the interrupts back"
           >:: test_console_delays;
           "a leg is held two walking tiles past its tiles"
           >:: test_hold_two_tiles_past;
           "a hold with no battle passes" >:: test_plain_hold_passes;
           "a wild battle on the way is fled" >:: test_battle_fled;
           "after the battle the leg is held again" >:: test_battle_hold_again;
           "a hold with a fled battle passes" >:: test_battle_passes;
         ])

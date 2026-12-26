(* Sevault Canyon's Michelle, who wanders south of (12, 61) and sees one tile:
   she stands on (12, 62) and her text comes 48 ms into the player's step south
   onto that tile, before a step could have set it off. The player still stands
   on (12, 61), so the walk goes round her. A text after the step finds the
   player on (12, 62), as before. On the way back north, three tiles she may
   see are walked before the leg west onto (12, 62). When she stands on (12, 62)
   and says nothing, the step south is blocked: the map stays still, and the
   step is held again until it scrolls. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module S = Scripted_screen
module Sim = Overworld_sim
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk

let canyon = "SevenIsland_SevaultCanyon"
let w = mgba_world [ canyon ]

let goal (x, y) : Pokemon_engine.Pose.grid =
  { map = canyon; tiles = [ { x; y } ]; facing = None }

type walked = {
  ended : (Route_walk.at, string) result;
  fought : int;
  lines : string list;
}

(* A trainer's text [text_ms] into the press [on_press]; B on it opens the
   battle. *)
let speaks ~on_press ~text_ms screen (p : S.press) =
  if S.holds_dpad p && p.index = on_press then
    S.show screen ~at_ms:(p.at_ms + text_ms) S.Dialog
  else if List.mem Wire.B p.buttons && S.screen_at screen p.at_ms = S.Dialog
  then S.show screen ~at_ms:(p.at_ms + 200) S.Battle

(* The canyon's map on the screen, seen from (12, 61) until [walks_on]'s hold
   ends, then from (12, 62): the holds before it are blocked. *)
let shows_map ~walks_on (screen : S.t) =
  let speak = screen.react in
  let walked_at = ref max_int in
  screen.react <-
    (fun screen p ->
      if S.holds_dpad p && p.index = walks_on then
        walked_at := p.at_ms + p.hold_ms;
      speak screen p);
  let shot y = Sim.camera_shot ~scene:0 { x = 12; y } in
  let before = shot 61 and after = shot 62 in
  screen.more_probes <-
    (fun ~subscribed shown ->
      if shown = S.Overworld && List.mem Sim.screen_probe.id subscribed then
        [
          ( Sim.screen_probe.id,
            if screen.clock_ms >= !walked_at then after else before );
        ]
      else [])

let walk ?walks_on ~from:(x, y) ~facing ~target ~on_press ~text_ms () =
  let log = ref [] and fought = ref 0 in
  let screen = S.create ~react:(speaks ~on_press ~text_ms) () in
  Option.iter (fun walks_on -> shows_map ~walks_on screen) walks_on;
  let walker : Route_walk.t =
    {
      world = w;
      gait = Walking;
      flee = (fun () -> Ok ());
      fight_trainer =
        (fun () ->
          incr fought;
          S.show screen ~at_ms:screen.S.clock_ms S.Overworld;
          Ok ());
      watch_trainers = true;
      walked = Frlg_overworld.Walked_trail.create ();
      delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
      log = (fun line -> log := line :: !log);
    }
  in
  let start = place w canyon x y and facing = Some facing in
  let ended =
    match Route_target.plan w ~from:start ~facing (goal target) with
    | Error e -> Error ("no plan: " ^ e)
    | Ok legs ->
        S.run screen (fun () ->
            Route_walk.walk walker { place = start; facing } legs)
        |> Result.map_error Pokemon_engine.Failure.cause_to_string
  in
  { ended; fought = !fought; lines = List.rev !log }

(* The walk's log holds [line]. *)
let logged line lines =
  assert_that (String.concat "\n" lines) (contains_substring line)

let case name ~text_ms check =
  name >:: fun _ ->
  check
    (walk ~from:(12, 61) ~facing:Direction.South ~target:(12, 65) ~on_press:0
       ~text_ms ())

let case_north name check =
  name >:: fun _ ->
  check
    (walk ~from:(13, 64) ~facing:Direction.North ~target:(12, 62) ~on_press:2
       ~text_ms:48 ())

let never = -1

(* South 1 onto (12, 62), her text (if any) on [on_press]. *)
let case_blocked name ~walks_on ?(on_press = never) check =
  name >:: fun _ ->
  check
    (walk ~walks_on ~from:(12, 61) ~facing:Direction.South ~target:(12, 62)
       ~on_press ~text_ms:1400 ())

let held_again =
  "Route: the screen moved 0 of 1 tiles: a step was blocked; the other 1 held \
   again after 350ms."

let () =
  run_test_tt_main
    ("sevault_canyon"
    >::: [
           case "a text before any step: the player is on the leg's start"
             ~text_ms:48 (fun r ->
               logged "Route: the trainer stands on (12, 62); on from (12, 61)."
                 r.lines);
           case "a text before any step: round her, west first" ~text_ms:48
             (fun r -> logged "Route: west 1" r.lines);
           case "a text before any step: to the target" ~text_ms:48 (fun r ->
               assert_that r.ended
                 (is_ok_and_holds
                    (field
                       (fun (a : Route_walk.at) -> a.place)
                       (equal_to ~printer:(place_text w) (place w canyon 12 65)))));
           case "a text before any step: one battle" ~text_ms:48 (fun r ->
               assert_that r.fought (equal_to ~printer:string_of_int 1));
           case "a text after the step: the player is a tile on" ~text_ms:1400
             (fun r ->
               logged
                 "Route: a trainer saw the player on (12, 62): their battle."
                 r.lines);
           case_north "a text before a later leg's step: the leg's start"
             (fun r ->
               logged
                 "Route: a trainer's text before the leg's first step: the \
                  player stands on (13, 62)."
                 r.lines);
           case_blocked "she stands on the tile, silent: the step held again"
             ~walks_on:1 (fun r -> logged held_again r.lines);
           case_blocked "the step held again walks: the walk ends" ~walks_on:1
             (fun r -> assert_that r.ended (is_ok_and_holds __));
           case_blocked "a step that walks at once is not held again"
             ~walks_on:0 (fun r ->
               assert_that (List.mem held_again r.lines) (equal_to false));
           case_blocked "she speaks after the step held again: her battle"
             ~walks_on:1 ~on_press:1 (fun r ->
               assert_that r.fought (equal_to ~printer:string_of_int 1));
           case_blocked "she never leaves the tile: walk_blocked"
             ~walks_on:never (fun r ->
               assert_that r.ended
                 (is_error_and_holds (contains_substring "walk_blocked")));
         ])

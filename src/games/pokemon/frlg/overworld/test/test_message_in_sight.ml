(* A text that comes up while the walk watches for a trainer: on Bond Bridge
   the player steps onto (66, 10), which Aroma Lady Violet sees. A Repel's end
   is a text no battle follows: the walk closes it, watches again and goes on;
   Violet may still speak after it. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module S = Scripted_screen
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk

let bridge = "ThreeIsland_BondBridge"
let w = mgba_world [ bridge; "ThreeIsland_BerryForest" ]

type walked = {
  ended : (Grid_maps.Connected_maps.place, string) result;
  fought : int;
  lines : string list;
}

(* The hold that ends on (66, 10), after the turn's tap. *)
let onto_seen_tile = 1

(* A text 2 s after that hold; each B closes the text up onto the next of
   [closes_onto]. *)
let text_in_sight closes_onto =
  let next = ref closes_onto in
  fun screen (p : S.press) ->
    if S.holds_dpad p && p.index = onto_seen_tile then
      S.show screen ~at_ms:(p.at_ms + p.hold_ms + 2000) S.Dialog
    else if p.buttons = [ Wire.B ] && S.screen_at screen p.at_ms = S.Dialog then
      match !next with
      | [] -> ()
      | shows :: rest ->
          next := rest;
          List.iter
            (fun (after_ms, s) -> S.show screen ~at_ms:(p.at_ms + after_ms) s)
            shows

let walk_past_violet closes_onto =
  let log = ref [] and fought = ref 0 in
  let screen = S.create ~react:(text_in_sight closes_onto) () in
  let t : Route_walk.t =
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
  let from = place w bridge 66 8 in
  let goal : Pokemon_engine.Pose.grid =
    { map = bridge; tiles = [ { x = 60; y = 10 } ]; facing = None }
  in
  let ended =
    match Route_target.plan w ~from ~facing:(Some Direction.East) goal with
    | Error e -> Error ("no plan: " ^ e)
    | Ok legs -> (
        match
          S.run screen (fun () ->
              Route_walk.walk t
                { place = from; facing = Some Direction.East }
                legs)
        with
        | Ok at -> Ok at.place
        | Error cause -> Error (Pokemon_engine.Failure.cause_to_string cause))
  in
  { ended; fought = !fought; lines = List.rev !log }

let repel_ends = lazy (walk_past_violet [ [ (1, S.Overworld) ] ])

(* Violet's text 1.5 s after the Repel's is closed. *)
let repel_then_violet =
  lazy
    (walk_past_violet
       [ [ (1, S.Overworld); (1500, S.Dialog) ]; [ (1, S.Battle) ] ])

let fights n walked =
  assert_that walked.fought (equal_to ~printer:string_of_int n)

let on_the_goal walked =
  assert_that walked.ended
    (is_ok_and_holds (equal_to ~printer:(place_text w) (place w bridge 60 10)))

let at_the_seen_tile lines walked =
  assert_that
    (List.filter (String.ends_with ~suffix:".") walked.lines)
    (elements_are (List.map (equal_to ~printer:Fun.id) lines))

let case name walked check = name >:: fun _ -> check (Lazy.force walked)
let message = "Route: a message on (66, 10) that no battle followed."

let () =
  run_test_tt_main
    ("message_in_sight"
    >::: [
           case "a Repel's end is no trainer's battle" repel_ends (fights 0);
           case "a Repel's end: the walk goes on to its goal" repel_ends
             on_the_goal;
           case "a Repel's end: Violet is watched for again" repel_ends
             (at_the_seen_tile
                [ message; "Route: no trainer spoke on (66, 10) in 3034ms." ]);
           case "Violet speaks after a Repel's end: one battle"
             repel_then_violet (fights 1);
           case "Violet speaks after a Repel's end: on from where she stands"
             repel_then_violet
             (at_the_seen_tile
                [
                  message;
                  "Route: a trainer saw the player on (66, 10): their battle.";
                  "Route: the trainer stands on (67, 10); on from (66, 10).";
                ]);
           case "Violet speaks after a Repel's end: on to the goal"
             repel_then_violet on_the_goal;
         ])

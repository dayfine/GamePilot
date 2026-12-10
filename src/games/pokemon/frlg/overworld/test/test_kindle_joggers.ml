(* Kindle Road's joggers, Black Belts Hugh (11, 64) and Shea (16, 64), who
   walk row 64 (console B, Moltres run 4, 2026-12-08): the walk north up
   column 13 from (13, 66) was blocked twice by a jogger standing on the tile
   ahead, and the player stopped on (13, 64) while the walk reckoned (13, 61).
   The screen can't tell a blocked step from a walked one, so the scripted
   screen walks every step; the trainer battle that came during the next
   walk's first leg is what places the player. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module S = Scripted_screen
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk

let kindle = "OneIsland_KindleRoad"
let w = mgba_world [ kindle ]

let goal (x, y) facing : Pokemon_engine.Pose.grid =
  { map = kindle; tiles = [ { x; y } ]; facing }

let walker screen log fought : Route_walk.t =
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
    flash_delay_ms =
      Frlg_overworld.Walk_interrupts.wild_flash_delay_ms ~console:false;
    log = (fun line -> log := line :: !log);
  }

let walk_to t screen (at : Route_walk.at) target =
  match Route_target.plan w ~from:at.place ~facing:at.facing target with
  | Error e -> Error ("no plan: " ^ e)
  | Ok legs -> (
      match S.run screen (fun () -> Route_walk.walk t at legs) with
      | Ok at -> Ok at
      | Error cause -> Error (Pokemon_engine.Failure.cause_to_string cause))

(* A jogger's text 300 ms into the first hold after [after] presses; B on it
   opens his battle. *)
let speaks_on_hold_after after screen (p : S.press) =
  if S.holds_dpad p && p.index = after then
    S.show screen ~at_ms:(p.at_ms + 300) S.Dialog
  else if List.mem Wire.B p.buttons && S.screen_at screen p.at_ms = S.Dialog
  then S.show screen ~at_ms:(p.at_ms + 200) S.Battle

type walked = {
  ended : (Route_walk.at, string) result;
  fought : int;
  lines : string list;
}

(* From [from] to (13, 61), then on to the north shore (11, 52), with a
   jogger's battle on the second walk's first hold. *)
let to_the_gap_then_north ~from:(x, y) =
  let log = ref [] and fought = ref 0 in
  let screen = S.create () in
  let t = walker screen log fought in
  let start : Route_walk.at =
    { place = place w kindle x y; facing = Some Direction.North }
  in
  let ended =
    Result.bind
      (walk_to t screen start (goal (13, 61) (Some Direction.North)))
      (fun gap ->
        screen.S.react <- speaks_on_hold_after (List.length screen.S.presses);
        walk_to t screen gap (goal (11, 52) (Some Direction.North)))
  in
  { ended; fought = !fought; lines = List.rev !log }

let at_shore =
  is_ok_and_holds
    (field
       (fun (a : Route_walk.at) -> a.place)
       (equal_to ~printer:(place_text w) (place w kindle 11 52)))

(* The walk's log holds [line]. *)
let logged line lines =
  assert_that (String.concat "\n" lines) (contains_substring line)

let case name ~from check =
  name >:: fun _ -> check (to_the_gap_then_north ~from)

let () =
  run_test_tt_main
    ("kindle_joggers"
    >::: [
           case "a battle on the walk on from the gap: on to the shore"
             ~from:(13, 66) (fun r -> assert_that r.ended at_shore);
           case "a battle on the walk on from the gap: one fought" ~from:(13, 66)
             (fun r -> assert_that r.fought (equal_to ~printer:string_of_int 1));
           case "a battle on the walk on from the gap: placed on row 64"
             ~from:(13, 66) (fun r ->
               logged
                 "Route: only (13, 64) of the tiles walked is in an unbeaten \
                  trainer's sight: the player stands there."
                 r.lines);
           case "no tile walked in a trainer's sight: on to the shore"
             ~from:(13, 62) (fun r -> assert_that r.ended at_shore);
           case "no tile walked in a trainer's sight: on as reckoned"
             ~from:(13, 62) (fun r ->
               logged
                 "Route: a trainer's battle mid-leg, 0 tiles walked in sight; \
                  on as reckoned."
                 r.lines);
         ])

(* Kindle Road's joggers, Black Belts Hugh (11, 64) and Shea (16, 64), who
   walk row 64 (console B, Moltres run 4, 2026-12-08): the walk north up
   column 13 from (13, 66) was blocked twice by a jogger standing on the tile
   ahead, and the player stopped on (13, 64) while the walk reckoned (13, 61).
   The screen can't tell a blocked step from a walked one, so the scripted
   screen walks every step; the trainer battle that came during the next
   walk's first leg is what places the player. *)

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

(* From [from] to (13, 61), then on to the north shore (11, 52), with a
   jogger's battle on the second walk's first hold. *)
let to_the_gap_then_north ~from:(x, y) () =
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
        log :=
          ("-- through the gap, reckoned " ^ place_text w gap.place) :: !log;
        screen.S.react <- speaks_on_hold_after (List.length screen.S.presses);
        walk_to t screen gap (goal (11, 52) (Some Direction.North)))
  in
  let outcome =
    match ended with
    | Ok at -> "at " ^ place_text w at.place
    | Error e -> "failed " ^ e
  in
  String.concat "\n"
    (Printf.sprintf "%s; fought %d" outcome !fought :: List.rev !log)

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "kindle_joggers"
    [
      case
        "a jogger's battle on the walk on from the gap places the player on \
         row 64"
        (to_the_gap_then_north ~from:(13, 66))
        "at OneIsland_KindleRoad (11, 52); fought 1\n\
         Route: north 2\n\
         Route: no trainer spoke on (13, 64) in 2767ms.\n\
         Route: north 3\n\
         -- through the gap, reckoned OneIsland_KindleRoad (13, 61)\n\
         Route: west 2 (to wall)\n\
         Route: only (13, 64) of the tiles walked is in an unbeaten trainer's \
         sight: the player stands there.\n\
         Route: the trainer stands on (14, 64) or (12, 64); on from (13, 64).\n\
         Route: north 3\n\
         Route: west 2 (to wall)\n\
         Route: north 9 (to wall)";
      case
        "a battle when no tile walked is in a trainer's sight: on as reckoned"
        (to_the_gap_then_north ~from:(13, 62))
        "at OneIsland_KindleRoad (11, 52); fought 1\n\
         Route: north 1\n\
         -- through the gap, reckoned OneIsland_KindleRoad (13, 61)\n\
         Route: west 2 (to wall)\n\
         Route: a trainer's battle mid-leg, 0 tiles walked in sight; on as \
         reckoned.\n\
         Leg: a message after 1ms, walking to the wall again.\n\
         Route: north 9 (to wall)";
    ]

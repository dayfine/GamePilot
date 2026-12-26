(* Kindle Road's joggers, Black Belts Hugh (11, 64) and Shea (16, 64), who
   walk row 64 (console B, Moltres run 4, 2026-12-08): the walk north up
   column 13 from (13, 66) was blocked twice by a jogger standing on the tile
   ahead, and the player stopped on (13, 64) while the walk reckoned (13, 61).
   The screen can't tell a blocked step from a walked one, so the scripted
   screen walks every step; the trainer battle that came during the next
   walk's first leg is what places the player.

   Row 64 is open from x=11 to 16. Hugh walks 11 to 13 and Shea 14 to 16, so no
   column is clear of both. Plans go north up column 14, which only Shea
   reaches: he is on it 32 frames of his 64, a bump holds the player as long
   (pokefirered's WalkInPlaceSlow), and the hold from (14, 65) to the rock is
   longer, so it always outlasts him. The overworld sim's people stand still,
   so [with_shea] stops its holds where he is. One fact a case. *)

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
    delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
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

type leg_kind = Grid_planning.Leg.kind =
  | Walk of { tiles : int; to_wall : bool }
  | Special_step of
      (Grid_planning.Leg.special_step
      [@printer fun fmt _ -> Format.pp_print_string fmt "a special step"])
  | Face
[@@deriving show]

let leg_kinds (x, y) to_y facing =
  Route_target.plan w ~from:(place w kindle x y) ~facing:(Some facing)
    (goal (x, to_y) (Some facing))
  |> Result.map
       (List.map (fun (l : _ Grid_planning.Leg.t) : leg_kind -> l.kind))

(* The walk from (x, y) up its column is this one leg. *)
let leg_case name start to_y facing expected =
  name >:: fun _ ->
  assert_that
    (leg_kinds start to_y facing)
    (is_ok_and_holds
       (elements_are [ equal_to ~printer:show_leg_kind expected ]))

module Sim = Overworld_sim

let row = 64
let frame_ms = 1000. /. 60.
let jog_frames = 64
let bump_ms = 533

(* Whether Shea, [phase] frames into his jog at time 0, is on (14, 64): on his
   way there from (15, 64), and until he is back on it. *)
let shea_on_14 ~phase ms =
  let frame =
    (phase + int_of_float (float_of_int ms /. frame_ms)) mod jog_frames
  in
  frame >= jog_frames / 4 && frame < 3 * jog_frames / 4

(* When a hold that comes to Shea's tile at [at] steps onto it: the game tries
   again after each bump. *)
let rec clear_at ~phase at =
  if shea_on_14 ~phase at then clear_at ~phase (at + bump_ms) else at

(* The sim's holds north up column 14, stopped below row 64 while Shea is on
   it. *)
let with_shea ~phase (sim : Sim.t) =
  let react = sim.screen.S.react in
  sim.screen.S.react <-
    (fun screen (p : S.press) ->
      let below = sim.place.tile.y - row - 1 in
      if sim.place.tile.x <> 14 || below < 0 || not (List.mem Wire.Up p.buttons)
      then react screen p
      else
        let mechanics = Grid_maps.Move_mechanics.frlg in
        let gait =
          if List.mem Wire.B p.buttons then mechanics.run else mechanics.walk
        in
        let reach =
          below * Grid_maps.Move_mechanics.along gait.tile Direction.North
        in
        if p.hold_ms <= reach then react screen p
        else (
          if reach > 0 then react screen { p with hold_ms = reach };
          let at_ms = clear_at ~phase (p.at_ms + reach) in
          let hold_ms = p.at_ms + p.hold_ms - at_ms in
          if hold_ms > 0 then react screen { p with at_ms; hold_ms }))

(* The plans' two walks, to the rock and on to the north shore, with Shea
   [phase] frames into his jog: where the player stands after them. *)
let past_shea phase =
  let sim =
    Sim.create ~shows_map:true w (place w kindle 14 66) Direction.North
  in
  with_shea ~phase sim;
  let t = { (walker sim.screen (ref []) (ref 0)) with flee = Sim.flee sim } in
  let start : Route_walk.at =
    { place = sim.place; facing = Some Direction.North }
  in
  Result.bind
    (walk_to t sim.screen start (goal (14, 59) (Some Direction.North)))
    (fun rock ->
      walk_to t sim.screen rock (goal (11, 52) (Some Direction.North)))
  |> Result.map (fun (_ : Route_walk.at) -> place_text w sim.place)

let every_phase_case =
  "north up column 14: past Shea at every frame of his jog" >:: fun _ ->
  let shore = Ok (place_text w (place w kindle 11 52)) in
  let missed =
    List.filter
      (fun phase -> past_shea phase <> shore)
      (List.init jog_frames Fun.id)
  in
  assert_that missed
    (equal_to
       ~printer:(fun l -> String.concat " " (List.map string_of_int l))
       [])

let case name ~from check =
  name >:: fun _ -> check (to_the_gap_then_north ~from)

let () =
  run_test_tt_main
    ("kindle_joggers"
    >::: [
           leg_case "north up column 14" (14, 66) 59 Direction.North
             (Walk { tiles = 7; to_wall = true });
           leg_case "north up column 13: an open end" (13, 66) 61
             Direction.North
             (Walk { tiles = 5; to_wall = false });
           every_phase_case;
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

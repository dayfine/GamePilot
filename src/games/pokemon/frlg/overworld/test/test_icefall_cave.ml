(* Icefall Cave's floors (pret pokefirered FourIsland_IcefallCave_1F and _B1F):
   1F's thin ice crossed once each on the way to the tile below the hole to
   B1F's top room; on B1F, the ice slid round from where 1F's (16, 9) drops the
   player to the ladder (15, 16) up to HM07. Then the way to Lorelei: from HM07
   back to the Entrance, on its water below the falls (x 15 to 19, y 14 to 20,
   MB_WATERFALL in pret's layout), and from the top of the falls to the Back.
   Planned and walked on the overworld sim, running. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim
module Steps = Frlg_overworld.Frlg_steps

let names =
  [
    "FourIsland_IcefallCave_Entrance";
    "FourIsland_IcefallCave_1F";
    "FourIsland_IcefallCave_B1F";
    "FourIsland_IcefallCave_Back";
  ]

let w = mgba_world names
let f1 x y = place w "FourIsland_IcefallCave_1F" x y
let b1f x y = place w "FourIsland_IcefallCave_B1F" x y
let entrance x y = place w "FourIsland_IcefallCave_Entrance" x y

let goal map (x, y) facing : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing = Some facing }

let below_hm07 = goal "FourIsland_IcefallCave_1F" (13, 16) Direction.West
let below_top_hole = goal "FourIsland_IcefallCave_1F" (8, 4) Direction.North
let above_east_hole = goal "FourIsland_IcefallCave_1F" (16, 8) Direction.South
let west_bank = goal "FourIsland_IcefallCave_Entrance" (12, 22) Direction.East

let below_falls =
  goal "FourIsland_IcefallCave_Entrance" (17, 21) Direction.North

let below_lorelei = goal "FourIsland_IcefallCave_Back" (12, 19) Direction.North

let plan from facing target =
  Frlg_overworld.Route_target.plan w ~from ~facing:(Some facing) target

let legs_of from facing target = legs_text w (plan from facing target)

(* Walks the planned legs on the sim, running; where the player ends. *)
let walk from facing target =
  let sim = Sim.create w from facing in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world = w;
      gait = Running;
      flee = Sim.flee sim;
      fight_trainer = (fun () -> Sim.flee sim ());
      watch_trainers = false;
      walked = Frlg_overworld.Walked_trail.create ();
      delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
      log = ignore;
    }
  in
  let walked =
    Sim.run sim (fun () ->
        Frlg_overworld.Route_walk.walk walker
          { place = from; facing = Some facing }
          (Result.get_ok (plan from facing target)))
  in
  (sim, walked)

let text = equal_to ~printer:Fun.id
let at p = equal_to ~printer:(place_text w) p

let press_text from d =
  match Steps.press w from d with
  | Some step -> place_text w step.next
  | None -> "none"

let presses =
  [
    ( "a step onto ice slides on to the wall" >:: fun _ ->
      assert_that
        (press_text (b1f 16 9) North)
        (text "FourIsland_IcefallCave_B1F (16, 6)") );
    ( "a slide stops on the first tile off the ice" >:: fun _ ->
      assert_that
        (press_text (b1f 17 13) South)
        (text "FourIsland_IcefallCave_B1F (17, 14)") );
    ( "a slide's tiles" >:: fun _ ->
      assert_that
        (Steps.slide_tiles w (b1f 16 6) East)
        (equal_to ~printer:[%show: int option] (Some 3)) );
    ( "a step off the ice is no slide" >:: fun _ ->
      assert_that
        (Steps.slide_tiles w (b1f 17 13) South)
        (equal_to ~printer:[%show: int option] None) );
    ( "a slide's time: a run's tiles" >:: fun _ ->
      assert_that
        (Frlg_overworld.Ice_floor.press_time ~running:true 5)
        (equal_to ~printer:string_of_int 5) );
    ( "a slide's time walking: the first tile, then half a tile each"
    >:: fun _ ->
      assert_that
        (Frlg_overworld.Ice_floor.press_time ~running:false 4)
        (equal_to ~printer:string_of_int 3) );
    ( "thin ice is stepped onto" >:: fun _ ->
      assert_that
        (press_text (f1 8 15) North)
        (text "FourIsland_IcefallCave_1F (8, 14)") );
  ]

let routes =
  [
    ( "1F: from the mouth over the thin ice, below the hole to B1F's top"
    >:: fun _ ->
      assert_that
        (legs_of (f1 3 17) North below_top_hole)
        (text
           "east 5 -> FourIsland_IcefallCave_1F (8, 17) east; north 8 -> \
            FourIsland_IcefallCave_1F (8, 9) north; west 2 (to wall) -> \
            FourIsland_IcefallCave_1F (6, 9) west; north 3 (to wall) -> \
            FourIsland_IcefallCave_1F (6, 6) north; east 1 (to wall) -> \
            FourIsland_IcefallCave_1F (7, 6) east; north 2 -> \
            FourIsland_IcefallCave_1F (7, 4) north; east 1 -> \
            FourIsland_IcefallCave_1F (8, 4) east; face north -> \
            FourIsland_IcefallCave_1F (8, 4) north") );
    ( "B1F: up its ladder to 1F's east room, above its hole" >:: fun _ ->
      assert_that
        (legs_of (b1f 8 3) South above_east_hole)
        (text
           "east 4 (warp) -> FourIsland_IcefallCave_1F (12, 3) east; east 2 -> \
            FourIsland_IcefallCave_1F (14, 3) east; south 4 (to wall) -> \
            FourIsland_IcefallCave_1F (14, 7) south; east 2 (to wall) -> \
            FourIsland_IcefallCave_1F (16, 7) east; south 1 -> \
            FourIsland_IcefallCave_1F (16, 8) south") );
    ( "B1F: over the ice to the ladder, and beside HM07" >:: fun _ ->
      assert_that
        (legs_of (b1f 16 9) South below_hm07)
        (text
           "north 1 (to wall) -> FourIsland_IcefallCave_B1F (16, 6) north; \
            east 1 (to wall) -> FourIsland_IcefallCave_B1F (19, 6) east; south \
            1 (to wall) -> FourIsland_IcefallCave_B1F (19, 13) south; west 1 \
            (to wall) -> FourIsland_IcefallCave_B1F (17, 13) west; south 3 (to \
            wall) -> FourIsland_IcefallCave_B1F (17, 16) south; west 2 (warp) \
            -> FourIsland_IcefallCave_1F (15, 16) west; west 2 (to wall) -> \
            FourIsland_IcefallCave_1F (13, 16) west") );
  ]

let lorelei_routes =
  [
    ( "1F: from HM07 over the ledge to the mouth, and the Entrance's west bank"
    >:: fun _ ->
      assert_that
        (legs_of (f1 13 16) West west_bank)
        (text
           "south 1 (to wall) -> FourIsland_IcefallCave_1F (13, 17) south; \
            west 9 -> FourIsland_IcefallCave_1F (3, 17) west; south 1 (warp) \
            -> FourIsland_IcefallCave_Entrance (10, 22) south; east 2 (to \
            wall) -> FourIsland_IcefallCave_Entrance (12, 22) east") );
    ( "Entrance: on the water to below the falls, the last step north"
    >:: fun _ ->
      assert_that
        (legs_of (entrance 13 22) East below_falls)
        (text
           "east 4 -> FourIsland_IcefallCave_Entrance (17, 22) east; north 1 \
            -> FourIsland_IcefallCave_Entrance (17, 21) north") );
    ( "Entrance: from the top of the falls ashore, 1F's north part, the Back"
    >:: fun _ ->
      assert_that
        (legs_of (entrance 17 13) North below_lorelei)
        (text
           "north 4 -> FourIsland_IcefallCave_Entrance (17, 9) north; west 8 \
            -> FourIsland_IcefallCave_Entrance (9, 9) west; north 2 (warp) -> \
            FourIsland_IcefallCave_1F (2, 8) north; east 1 -> \
            FourIsland_IcefallCave_1F (3, 8) east; north 2 (warp) -> \
            FourIsland_IcefallCave_Back (12, 23) north; north 4 -> \
            FourIsland_IcefallCave_Back (12, 19) north") );
  ]

let walks =
  [
    ( "the ice walked on the sim ends beside HM07" >:: fun _ ->
      let sim, walked = walk (b1f 16 9) South below_hm07 in
      assert_that walked is_ok;
      assert_that sim.place (at (f1 13 16)) );
  ]

let () =
  run_test_tt_main
    ("icefall_cave" >::: presses @ routes @ lorelei_routes @ walks)

(* Sevii story 15's walks (pret pokefirered SixIsland_*, FourIsland): from
   Four Island's Fly landing to the Seagallop's sailor; from Six Island's
   harbor over the Water Path to its south end, past the hiker Earl's lines;
   over Ruin Valley to the tile below the Dotted Hole's door (24, 25), round by
   its west stairs since its grass (elevation 3) does not step onto its plateau
   (5), past the hikers Stanly and Foster; and down the Dotted Hole's holes, 1F (6, 5), B1F
   north (6, 1), B2F west (1, 5), B3F east (11, 5), B4F south (6, 9), to below
   the Sapphire. Each floor's landing (6, 7) is plain floor, not a warp. Planned
   and walked on the overworld sim, running. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let names =
  [
    "FourIsland";
    "FourIsland_Harbor";
    "SixIsland";
    "SixIsland_Harbor";
    "SixIsland_WaterPath";
    "SixIsland_RuinValley";
    "SixIsland_DottedHole_1F";
    "SixIsland_DottedHole_B1F";
    "SixIsland_DottedHole_B2F";
    "SixIsland_DottedHole_B3F";
    "SixIsland_DottedHole_B4F";
    "SixIsland_DottedHole_SapphireRoom";
  ]

let w = mgba_world names

(* The Dotted Hole's route opts in to the holes ([avoid_holes: false]). *)
let dropping = Frlg_overworld.Frlg_steps.with_avoid_holes w ~avoid_holes:false
let p = place w

let goal map (x, y) facing : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing = Some facing }

let sailor = goal "FourIsland_Harbor" (8, 5) Direction.South
let path_end = goal "SixIsland_WaterPath" (3, 91) Direction.West
let east_wall = goal "SixIsland_RuinValley" (37, 11) Direction.West
let grass_north = goal "SixIsland_RuinValley" (37, 6) Direction.North
let grass_west = goal "SixIsland_RuinValley" (14, 6) Direction.West
let west_column = goal "SixIsland_RuinValley" (7, 24) Direction.South
let west_stairs_top = goal "SixIsland_RuinValley" (15, 19) Direction.North
let plateau_east = goal "SixIsland_RuinValley" (29, 14) Direction.East
let column_32_end = goal "SixIsland_RuinValley" (32, 25) Direction.South
let below_door = goal "SixIsland_RuinValley" (24, 25) Direction.North

let below_sapphire =
  goal "SixIsland_DottedHole_SapphireRoom" (7, 8) Direction.North

let plan world from facing target =
  Frlg_overworld.Route_target.plan world ~from ~facing:(Some facing) target

let legs_of ?(world = w) from facing target =
  legs_text w (plan world from facing target)

(* Walks the planned legs on the sim, running; where the player ends. *)
let walk ?(world = w) from facing target =
  let sim = Sim.create world from facing in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world;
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
          (Result.get_ok (plan world from facing target)))
  in
  (sim, walked)

let text = equal_to ~printer:Fun.id
let at p = equal_to ~printer:(place_text w) p

let routes =
  [
    ( "Four Island: from the Fly landing to above the Seagallop's sailor"
    >:: fun _ ->
      assert_that
        (legs_of (p "FourIsland" 18 21) South sailor)
        (text
           "west 8 -> FourIsland (10, 21) west; south 8 (warp) -> \
            FourIsland_Harbor (8, 3) south; south 2 (to wall) -> \
            FourIsland_Harbor (8, 5) south") );
    ( "Four Island: the Escape Rope's tile is cut off by water" >:: fun _ ->
      assert_that
        (legs_of (p "FourIsland" 38 13) South sailor)
        (text "error: no walk reaches FourIsland_Harbor (8, 5) south") );
    ( "Six Island to the Water Path's south end, through Earl's west line"
    >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_Harbor" 8 5) South path_end)
        (text
           "north 3 (warp) -> SixIsland (11, 23) north; east 1 (to wall) -> \
            SixIsland (12, 23) east; north 11 (to wall) -> SixIsland (12, 12) \
            north; east 21 (to wall) -> SixIsland_WaterPath (9, 52) east; \
            south 15 (to wall) -> SixIsland_WaterPath (9, 67) south; east 7 -> \
            SixIsland_WaterPath (16, 67) east; south 7 -> SixIsland_WaterPath \
            (16, 74) south; west 3 (to wall) -> SixIsland_WaterPath (13, 74) \
            west; north 2 (to wall) -> SixIsland_WaterPath (13, 72) north; \
            west 4 (to wall) -> SixIsland_WaterPath (9, 72) west; south 7 (to \
            wall) -> SixIsland_WaterPath (9, 79) south; west 2 (to wall) -> \
            SixIsland_WaterPath (7, 79) west; south 12 (to wall) -> \
            SixIsland_WaterPath (7, 91) south; west 4 -> SixIsland_WaterPath \
            (3, 91) west") );
    ( "Ruin Valley: over the connection to the wall (36, 11), one leg"
    >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_WaterPath" 3 91) West east_wall)
        (text "west 14 (to wall) -> SixIsland_RuinValley (37, 11) west") );
    ( "Ruin Valley: up the east grass and west along row 6, to walls"
    >:: fun _ ->
      assert_that
        ( legs_of (p "SixIsland_RuinValley" 37 11) West grass_north,
          legs_of (p "SixIsland_RuinValley" 37 6) North grass_west )
        (equal_to
           ( "north 5 (to wall) -> SixIsland_RuinValley (37, 6) north",
             "west 23 (to wall) -> SixIsland_RuinValley (14, 6) west" )) );
    ( "Ruin Valley: west along the grass and down its west column" >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_RuinValley" 14 6) West west_column)
        (text
           "south 1 -> SixIsland_RuinValley (14, 7) south; west 4 -> \
            SixIsland_RuinValley (10, 7) west; south 2 (to wall) -> \
            SixIsland_RuinValley (10, 9) south; west 3 -> SixIsland_RuinValley \
            (7, 9) west; south 15 (to wall) -> SixIsland_RuinValley (7, 24) \
            south") );
    ( "Ruin Valley: up the west stairs (17, 31) onto the plateau" >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_RuinValley" 7 24) South west_stairs_top)
        (text
           "east 5 (to wall) -> SixIsland_RuinValley (12, 24) east; south 8 -> \
            SixIsland_RuinValley (12, 32) south; east 5 (to wall) -> \
            SixIsland_RuinValley (17, 32) east; north 2 -> \
            SixIsland_RuinValley (17, 30) north; west 2 (to wall) -> \
            SixIsland_RuinValley (15, 30) west; north 11 (to wall) -> \
            SixIsland_RuinValley (15, 19) north") );
    ( "Ruin Valley: east over the plateau, then down column 32" >:: fun _ ->
      assert_that
        ( legs_of (p "SixIsland_RuinValley" 15 19) North plateau_east,
          legs_of (p "SixIsland_RuinValley" 29 14) East column_32_end )
        (equal_to
           ( "east 3 (to wall) -> SixIsland_RuinValley (18, 19) east; north 5 \
              (to wall) -> SixIsland_RuinValley (18, 14) north; east 11 (to \
              wall) -> SixIsland_RuinValley (29, 14) east",
             "north 2 -> SixIsland_RuinValley (29, 12) north; east 3 -> \
              SixIsland_RuinValley (32, 12) east; south 13 (to wall) -> \
              SixIsland_RuinValley (32, 25) south" )) );
    ( "Ruin Valley: down the south stairs (27, 30) to below the door"
    >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_RuinValley" 32 25) South below_door)
        (text
           "east 1 -> SixIsland_RuinValley (33, 25) east; south 2 -> \
            SixIsland_RuinValley (33, 27) south; west 6 (to wall) -> \
            SixIsland_RuinValley (27, 27) west; south 4 -> \
            SixIsland_RuinValley (27, 31) south; west 3 -> \
            SixIsland_RuinValley (24, 31) west; north 6 -> \
            SixIsland_RuinValley (24, 25) north") );
    ( "the Dotted Hole: through the door and down the five right holes"
    >:: fun _ ->
      assert_that
        (legs_of ~world:dropping
           (p "SixIsland_RuinValley" 24 25)
           North below_sapphire)
        (text
           "north 1 (warp) -> SixIsland_DottedHole_1F (6, 9) north; north 4 \
            (warp) -> SixIsland_DottedHole_B1F (6, 7) south; west 1 (to wall) \
            -> SixIsland_DottedHole_B1F (5, 7) west; north 6 (to wall) -> \
            SixIsland_DottedHole_B1F (5, 1) north; east 1 (warp) -> \
            SixIsland_DottedHole_B2F (6, 7) south; north 1 (to wall) -> \
            SixIsland_DottedHole_B2F (6, 6) north; west 5 (to wall) -> \
            SixIsland_DottedHole_B2F (1, 6) west; north 1 (warp) -> \
            SixIsland_DottedHole_B3F (6, 7) south; east 5 (to wall) -> \
            SixIsland_DottedHole_B3F (11, 7) east; north 2 (warp) -> \
            SixIsland_DottedHole_B4F (6, 7) south; south 2 (warp) -> \
            SixIsland_DottedHole_SapphireRoom (5, 9) south; east 2 -> \
            SixIsland_DottedHole_SapphireRoom (7, 9) east; north 1 (to wall) \
            -> SixIsland_DottedHole_SapphireRoom (7, 8) north") );
    ( "the Dotted Hole: the holes kept off, no walk reaches the Sapphire"
    >:: fun _ ->
      assert_that
        (legs_of (p "SixIsland_RuinValley" 24 25) North below_sapphire)
        (text
           "error: no walk reaches SixIsland_DottedHole_SapphireRoom (7, 8) \
            north") );
  ]

let walks =
  [
    ( "the Water Path walked on the sim ends at its south end" >:: fun _ ->
      let sim, walked = walk (p "SixIsland_Harbor" 8 5) South path_end in
      assert_that walked is_ok;
      assert_that sim.place (at (p "SixIsland_WaterPath" 3 91)) );
    ( "Ruin Valley walked on the sim ends below the door" >:: fun _ ->
      let rv = p "SixIsland_RuinValley" in
      let ends =
        List.map
          (fun (from, facing, target) ->
            let sim, walked = walk from facing target in
            assert_that walked is_ok;
            place_text w sim.place)
          [
            (rv 37 11, Direction.West, grass_north);
            (rv 37 6, Direction.North, grass_west);
            (rv 14 6, Direction.West, west_column);
            (rv 7 24, Direction.South, west_stairs_top);
            (rv 15 19, Direction.North, plateau_east);
            (rv 29 14, Direction.East, column_32_end);
            (rv 32 25, Direction.South, below_door);
          ]
      in
      assert_that (String.concat "; " ends)
        (text
           "SixIsland_RuinValley (37, 6); SixIsland_RuinValley (14, 6); \
            SixIsland_RuinValley (7, 24); SixIsland_RuinValley (15, 19); \
            SixIsland_RuinValley (29, 14); SixIsland_RuinValley (32, 25); \
            SixIsland_RuinValley (24, 25)") );
    ( "the holes dropped through on the sim end below the Sapphire" >:: fun _ ->
      let sim, walked =
        walk ~world:dropping
          (p "SixIsland_RuinValley" 24 25)
          North below_sapphire
      in
      assert_that walked is_ok;
      assert_that sim.place (at (p "SixIsland_DottedHole_SapphireRoom" 7 8)) );
  ]

let () = run_test_tt_main ("six_island" >::: routes @ walks)

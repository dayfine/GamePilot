(* Sevii story 16 and 17a's walks (pret pokefirered's Five Island maps): from the
   Meadow's warehouse door (12, 22) a step into the Rocket Warehouse; from the
   east stop of its spin floor (22, 17) to the Admins' line, below Admin M
   (25, 12) and below Gideon (27, 5); and after the Escape Rope, from the
   door down to the Meadow's south shore (12, 34) and round the Meadow to the
   Seagallop's sailor. The spin floor's taps (16c) are not planned: the
   planner does not walk spin tiles. Planned and walked on the overworld sim,
   running. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let names =
  [
    "FiveIsland";
    "FiveIsland_Harbor";
    "FiveIsland_Meadow";
    "FiveIsland_RocketWarehouse";
  ]

let w = mgba_world names
let p = place w

let goal map (x, y) facing : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing = Some facing }

let warehouse = "FiveIsland_RocketWarehouse"
let inside_door = goal warehouse (24, 24) Direction.North
let before_admin_line = goal warehouse (23, 16) Direction.East
let below_admin_m = goal warehouse (25, 12) Direction.North
let below_gideon = goal warehouse (27, 5) Direction.North
let south_shore = goal "FiveIsland_Meadow" (12, 34) Direction.South
let sailor = goal "FiveIsland_Harbor" (8, 5) Direction.South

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

let routes =
  [
    ( "the Meadow: through the opened door, a step into the warehouse"
    >:: fun _ ->
      assert_that
        (legs_of (p "FiveIsland_Meadow" 12 22) North inside_door)
        (text
           "north 1 (warp) -> FiveIsland_RocketWarehouse (24, 25) north; north \
            1 -> FiveIsland_RocketWarehouse (24, 24) north") );
    ( "the warehouse: from the east stop to the Admins' line" >:: fun _ ->
      assert_that
        (legs_of (p warehouse 22 17) East before_admin_line)
        (text
           "north 1 (to wall) -> FiveIsland_RocketWarehouse (22, 16) north; \
            east 1 -> FiveIsland_RocketWarehouse (23, 16) east") );
    ( "the warehouse: below Admin M, then below Gideon" >:: fun _ ->
      assert_that
        ( legs_of (p warehouse 24 16) East below_admin_m,
          legs_of (p warehouse 25 12) North below_gideon )
        (equal_to
           ( "north 4 -> FiveIsland_RocketWarehouse (24, 12) north; east 1 -> \
              FiveIsland_RocketWarehouse (25, 12) east; face north -> \
              FiveIsland_RocketWarehouse (25, 12) north",
             "west 3 (to wall) -> FiveIsland_RocketWarehouse (22, 12) west; \
              north 7 -> FiveIsland_RocketWarehouse (22, 5) north; east 5 (to \
              wall) -> FiveIsland_RocketWarehouse (27, 5) east; face north -> \
              FiveIsland_RocketWarehouse (27, 5) north" )) );
    ( "the Meadow: from the door down to the south shore, one leg" >:: fun _ ->
      assert_that
        (legs_of (p "FiveIsland_Meadow" 12 22) South south_shore)
        (text "south 12 (to wall) -> FiveIsland_Meadow (12, 34) south") );
    ( "the Meadow: round by row 6 and its west edge to the sailor" >:: fun _ ->
      assert_that
        (legs_of (p "FiveIsland_Meadow" 12 34) South sailor)
        (text
           "east 2 (to wall) -> FiveIsland_Meadow (14, 34) east; north 3 (to \
            wall) -> FiveIsland_Meadow (14, 31) north; east 2 (to wall) -> \
            FiveIsland_Meadow (16, 31) east; south 1 (to wall) -> \
            FiveIsland_Meadow (16, 32) south; east 3 -> FiveIsland_Meadow (19, \
            32) east; north 17 -> FiveIsland_Meadow (19, 15) north; west 3 -> \
            FiveIsland_Meadow (16, 15) west; north 4 (to wall) -> \
            FiveIsland_Meadow (16, 11) north; east 3 (to wall) -> \
            FiveIsland_Meadow (19, 11) east; north 5 (to wall) -> \
            FiveIsland_Meadow (19, 6) north; west 15 (to wall) -> \
            FiveIsland_Meadow (4, 6) west; south 3 (to wall) -> \
            FiveIsland_Meadow (4, 9) south; west 2 (to wall) -> \
            FiveIsland_Meadow (2, 9) west; south 3 (to wall) -> \
            FiveIsland_Meadow (2, 12) south; west 14 -> FiveIsland (12, 12) \
            west; south 3 (warp) -> FiveIsland_Harbor (8, 3) south; south 2 \
            (to wall) -> FiveIsland_Harbor (8, 5) south") );
  ]

let walks =
  List.map
    (fun (name, from, facing, target, ends) ->
      Printf.sprintf "walked on the sim: %s" name >:: fun _ ->
      let sim, walked = walk from facing target in
      assert_that walked is_ok;
      assert_that sim.place (at ends))
    [
      ( "into the warehouse",
        p "FiveIsland_Meadow" 12 22,
        Direction.North,
        inside_door,
        p warehouse 24 24 );
      ( "below Gideon",
        p warehouse 25 12,
        Direction.North,
        below_gideon,
        p warehouse 27 5 );
      ( "the Meadow to the sailor",
        p "FiveIsland_Meadow" 12 34,
        Direction.South,
        sailor,
        p "FiveIsland_Harbor" 8 5 );
    ]

let () = run_test_tt_main ("five_island" >::: routes @ walks)

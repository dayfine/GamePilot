(* Sevii story 18's walks (pret pokefirered CeruleanCity, Route24 and
   the CeruleanCave floors): from Cerulean's Center up the Nugget Bridge to Route 24's
   west bank (8, 15); after Surf, down the river to beside the guard's tile
   (2, 13) and into the cave's mouth; then over 1F's water, up to 2F, down
   to B1F's stairs (13, 5), to B1F's bank (17, 19) and over the water to
   below Mewtwo (7, 13). The guard is gone once the Sevii network is linked
   (Scene_removed_people). Planned, and the land legs walked on the
   overworld sim, running. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let names =
  [
    "CeruleanCity";
    "CeruleanCity_PokemonCenter_1F";
    "Route24";
    "CeruleanCave_1F";
    "CeruleanCave_2F";
    "CeruleanCave_B1F";
  ]

let w = mgba_world names
let p = place w

let goal map (x, y) facing : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing = Some facing }

let west_bank = goal "Route24" (8, 15) Direction.South
let beside_guard = goal "CeruleanCity" (2, 13) Direction.West
let cave_mat = goal "CeruleanCave_1F" (33, 21) Direction.North
let first_bank = goal "CeruleanCave_1F" (36, 13) Direction.North
let b1f_bank = goal "CeruleanCave_B1F" (17, 19) Direction.South
let below_mewtwo = goal "CeruleanCave_B1F" (7, 13) Direction.North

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
    ( "Cerulean: from the nurse up the Nugget Bridge to Route 24's west bank"
    >:: fun _ ->
      assert_that
        (legs_of (p "CeruleanCity_PokemonCenter_1F" 7 4) North west_bank)
        (text
           "south 5 (warp) -> CeruleanCity (22, 20) south; west 13 -> \
            CeruleanCity (9, 20) west; north 8 (to wall) -> CeruleanCity (9, \
            12) north; east 14 -> CeruleanCity (23, 12) east; north 37 -> \
            Route24 (11, 15) north; west 3 -> Route24 (8, 15) west; face south \
            -> Route24 (8, 15) south") );
    ( "Route 24: down the river to beside the guard's tile, then the mouth"
    >:: fun _ ->
      assert_that
        ( legs_of (p "Route24" 8 16) South beside_guard,
          legs_of (p "CeruleanCity" 1 13) West cave_mat )
        (equal_to
           ( "south 28 (to wall) -> CeruleanCity (20, 4) south; west 16 (to \
              wall) -> CeruleanCity (4, 4) west; south 9 -> CeruleanCity (4, \
              13) south; west 1 -> CeruleanCity (3, 13) west; west 1 -> \
              CeruleanCity (2, 13) west",
             "north 1 (warp) -> CeruleanCave_1F (33, 21) north" )) );
    ( "Cerulean Cave: from the mat to 1F's bank" >:: fun _ ->
      assert_that
        (legs_of (p "CeruleanCave_1F" 33 21) North first_bank)
        (text
           "north 7 (to wall) -> CeruleanCave_1F (33, 14) north; east 3 -> \
            CeruleanCave_1F (36, 14) east; north 1 (to wall) -> \
            CeruleanCave_1F (36, 13) north") );
    ( "Cerulean Cave: B1F's bank, then over the water below Mewtwo" >:: fun _ ->
      assert_that
        ( legs_of (p "CeruleanCave_B1F" 13 5) South b1f_bank,
          legs_of (p "CeruleanCave_B1F" 17 20) South below_mewtwo )
        (equal_to
           ( "east 5 (to wall) -> CeruleanCave_B1F (18, 5) east; north 3 -> \
              CeruleanCave_B1F (18, 2) north; east 6 (to wall) -> \
              CeruleanCave_B1F (24, 2) east; south 2 (to wall) -> \
              CeruleanCave_B1F (24, 4) south; east 3 (to wall) -> \
              CeruleanCave_B1F (27, 4) east; south 3 (to wall) -> \
              CeruleanCave_B1F (27, 7) south; east 6 -> CeruleanCave_B1F (33, \
              7) east; south 13 -> CeruleanCave_B1F (33, 20) south; west 4 (to \
              wall) -> CeruleanCave_B1F (29, 20) west; north 3 (to wall) -> \
              CeruleanCave_B1F (29, 17) north; west 2 (to wall) -> \
              CeruleanCave_B1F (27, 17) west; north 7 -> CeruleanCave_B1F (27, \
              10) north; west 9 -> CeruleanCave_B1F (18, 10) west; south 4 (to \
              wall) -> CeruleanCave_B1F (18, 14) south; east 5 -> \
              CeruleanCave_B1F (23, 14) east; south 7 (to wall) -> \
              CeruleanCave_B1F (23, 21) south; west 3 (to wall) -> \
              CeruleanCave_B1F (20, 21) west; north 3 -> CeruleanCave_B1F (20, \
              18) north; west 3 -> CeruleanCave_B1F (17, 18) west; south 1 (to \
              wall) -> CeruleanCave_B1F (17, 19) south",
             "west 10 -> CeruleanCave_B1F (7, 20) west; north 5 -> \
              CeruleanCave_B1F (7, 15) north; north 2 (to wall) -> \
              CeruleanCave_B1F (7, 13) north" )) );
  ]

let walks =
  List.map
    (fun (name, from, facing, target, ends) ->
      Printf.sprintf "walked on the sim: %s" name >:: fun _ ->
      let sim, walked = walk from facing target in
      assert_that walked is_ok;
      assert_that sim.place (at ends))
    [
      ( "up the Nugget Bridge",
        p "CeruleanCity_PokemonCenter_1F" 7 4,
        Direction.North,
        west_bank,
        p "Route24" 8 15 );
      ( "1F's bank",
        p "CeruleanCave_1F" 33 21,
        Direction.North,
        first_bank,
        p "CeruleanCave_1F" 36 13 );
      ( "B1F's bank",
        p "CeruleanCave_B1F" 13 5,
        Direction.South,
        b1f_bank,
        p "CeruleanCave_B1F" 17 19 );
    ]

let () = run_test_tt_main ("cerulean_cave" >::: routes @ walks)

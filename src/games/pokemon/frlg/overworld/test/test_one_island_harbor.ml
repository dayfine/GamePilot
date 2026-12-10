(* One Island's walk from the Center down to the harbor's sailor, over the
   tile (12, 16) where Bill stood (Scene_removed_people): the first arrival's
   scene walks him into the Center and removes him for good, so a later walk
   south from town runs over his tile onto the harbor's south arrow warp
   (12, 18). Walked on the overworld sim of the console's island, with Bill
   gone; when the planner kept him, the walk south "to wall" before him ran
   onto the warp tile and the legs after it went astray (console runs
   2026-12-09-11-to-vermilion-testing-1 and -2: no_warp_fade). *)

open OUnit2
open Matchers
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let names = [ "OneIsland_PokemonCenter_1F"; "OneIsland"; "OneIsland_Harbor" ]

(* The runner's world, which plans the walk. *)
let planned = mgba_world names

(* The console's island after the first arrival: no Bill, whatever the
   runner's list of removed people says. *)
let console =
  world ~edge_stalls:false ~rock_stairs
    ~hidden:(fun o ->
      o.hide_flag = Some "FLAG_HIDE_ONE_ISLAND_BILL"
      || Frlg_overworld.Scene_only_people.hidden o
      || Frlg_overworld.Scene_removed_people.hidden o)
    names

let center_start = place console "OneIsland_PokemonCenter_1F" 15 7
let sailor = place console "OneIsland_Harbor" 8 5

let sailor_goal : Pokemon_engine.Pose.grid =
  { map = "OneIsland_Harbor"; tiles = [ { x = 8; y = 5 } ]; facing = None }

let legs () =
  Result.get_ok
    (Frlg_overworld.Route_target.plan planned
       ~from:(place planned "OneIsland_PokemonCenter_1F" 15 7)
       ~facing:(Some North) sailor_goal)

(* Walks the runner's legs on the console's island, running. *)
let walk () =
  let sim = Sim.create console center_start Grid_geometry.Direction.North in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world = planned;
      gait = Running;
      flee = Sim.flee sim;
      fight_trainer = (fun () -> Sim.flee sim ());
      watch_trainers = false;
      walked = Frlg_overworld.Walked_trail.create ();
      flash_delay_ms =
        Frlg_overworld.Walk_interrupts.wild_flash_delay_ms ~console:false;
      log = ignore;
    }
  in
  let walked =
    Sim.run sim (fun () ->
        Frlg_overworld.Route_walk.walk walker
          { place = center_start; facing = Some North }
          (legs ()))
  in
  (sim, walked)

let at p = equal_to ~printer:(place_text console) p

let tests =
  [
    ( "the legs run over Bill's tile to the harbor's warp" >:: fun _ ->
      assert_that
        (legs_text planned (Ok (legs ())))
        (equal_to ~printer:Fun.id
           "west 6 -> OneIsland_PokemonCenter_1F (9, 7) west; south 3 (warp) \
            -> OneIsland (14, 6) south; south 5 -> OneIsland (14, 11) south; \
            west 2 (to wall) -> OneIsland (12, 11) west; south 8 (warp) -> \
            OneIsland_Harbor (8, 3) south; south 2 (to wall) -> \
            OneIsland_Harbor (8, 5) south") );
    ( "the walk ends above the sailor" >:: fun _ ->
      let sim, _ = walk () in
      assert_that sim.place (at sailor) );
    ( "the walker reckons the walk done" >:: fun _ ->
      let _, walked = walk () in
      assert_that walked is_ok );
  ]

let () = run_test_tt_main ("one_island_harbor" >::: tests)

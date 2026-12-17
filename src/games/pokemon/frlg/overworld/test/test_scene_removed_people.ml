(* People a scene takes away (Scene_removed_people): Bill beside Celio on One
   Island's Center 1F (14, 6), the guard at Cerulean Cave's mouth (1, 13), and
   Bill on Cinnabar's Center 1F (11, 5). A step onto One Island Bill's or the
   guard's tile plans in the runner's world, where they are gone, and fails
   where they still stand. In Cinnabar's Center, hiding Bill lets the
   PC-to-nurse walk align on the table (11, 6) and counter (7, 3), which reaches
   the nurse whether Bill is absent or present, while the door-to-Bill walk
   still reaches (10, 5) with Bill present. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target
module Sim = Overworld_sim

let names = [ "OneIsland_PokemonCenter_1F"; "CeruleanCity" ]

(* The runner's world: both are gone. *)
let after = mgba_world names

(* Before their scenes: both still stand. *)
let before =
  world ~edge_stalls:false ~rock_stairs
    ~hidden:Frlg_overworld.Scene_only_people.hidden names

let cinnabar_maps =
  Grid_maps.Connected_maps.create
    (Frlg_overworld.Standard_center.with_rooms [ load "CinnabarIsland" ])

let cinnabar_world ~hidden =
  Frlg_overworld.Frlg_steps.world ~edge_stalls:false ~rock_stairs ~hidden
    cinnabar_maps

let cinnabar_runner =
  cinnabar_world ~hidden:(fun o ->
      Frlg_overworld.Scene_only_people.hidden o
      || Frlg_overworld.Scene_removed_people.hidden o)

let cinnabar_with_bill =
  cinnabar_world ~hidden:Frlg_overworld.Scene_only_people.hidden

let bill = ("OneIsland_PokemonCenter_1F", 14, 7)
let guard = ("CeruleanCity", 1, 14)

(* The legs from [from], facing north, to the tile [(gx, gy)] on its map. *)
let step w ~from:(map, x, y) (gx, gy) =
  let goal : Pokemon_engine.Pose.grid =
    { map; tiles = [ { x = gx; y = gy } ]; facing = None }
  in
  Route_target.plan w ~from:(place w map x y) ~facing:(Some Direction.North)
    goal

(* Where the last leg leaves the player, and facing which way. *)
let last_end (legs : Grid_maps.Connected_maps.place Grid_planning.Leg.t list) =
  match List.rev legs with
  | leg :: _ -> Some (leg.finish, leg.facing_after)
  | [] -> None

(* Planned, ending on [map]'s [(x, y)] facing north. *)
let ends_north_on w map (x, y) =
  is_ok_and_holds
    (matching last_end
       (pair
          (equal_to ~printer:(place_text w) (place w map x y))
          (equal_to ~printer:Direction.name Direction.North)))

let cinnabar_goal (x, y) facing : Pokemon_engine.Pose.grid =
  {
    map = "CinnabarIsland_PokemonCenter_1F";
    tiles = [ { x; y } ];
    facing = Some facing;
  }

let cinnabar_pc_to_nurse () =
  Route_target.plan cinnabar_runner
    ~from:(place cinnabar_runner "CinnabarIsland_PokemonCenter_1F" 11 2)
    ~facing:(Some Direction.North)
    (cinnabar_goal (7, 4) Direction.North)

let cinnabar_door_to_bill () =
  Route_target.plan cinnabar_runner
    ~from:(place cinnabar_runner "CinnabarIsland" 14 12)
    ~facing:(Some Direction.South)
    (cinnabar_goal (10, 5) Direction.East)

(* Walks legs planned in [cinnabar_runner] on [sim_world]. *)
let walk_cinnabar ~sim_world ~from:(map, x, y, facing) legs =
  let start = place sim_world map x y in
  let sim = Sim.create sim_world start facing in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world = cinnabar_runner;
      gait = Walking;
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
          { place = start; facing = Some facing }
          (Result.get_ok legs))
  in
  (sim, walked)

let assert_sim_ends sim_world (sim, walked) (x, y) facing =
  assert_that walked is_ok;
  assert_that
    (sim.Sim.place, sim.Sim.facing)
    (equal_to
       ~printer:(fun (p, d) -> place_text sim_world p ^ " " ^ Direction.name d)
       (place sim_world "CinnabarIsland_PokemonCenter_1F" x y, facing))

let tests =
  [
    ( "Bill's tile, after his scene" >:: fun _ ->
      assert_that
        (step after ~from:bill (14, 6))
        (ends_north_on after "OneIsland_PokemonCenter_1F" (14, 6)) );
    ( "Bill's tile, before it" >:: fun _ ->
      assert_that (step before ~from:bill (14, 6)) is_error );
    ( "the cave guard's tile, after he leaves" >:: fun _ ->
      assert_that
        (step after ~from:guard (1, 13))
        (ends_north_on after "CeruleanCity" (1, 13)) );
    ( "the cave guard's tile, before it" >:: fun _ ->
      assert_that (step before ~from:guard (1, 13)) is_error );
    ( "Cinnabar PC to nurse aligns on table and counter, not Bill" >:: fun _ ->
      assert_that
        (legs_text cinnabar_runner (cinnabar_pc_to_nurse ()))
        (equal_to ~printer:Fun.id
           "south 3 (to wall) -> CinnabarIsland_PokemonCenter_1F (11, 5) \
            south; west 4 -> CinnabarIsland_PokemonCenter_1F (7, 5) west; \
            north 1 (to wall) -> CinnabarIsland_PokemonCenter_1F (7, 4) north")
    );
    ( "Cinnabar PC to nurse reaches the nurse when Bill is absent" >:: fun _ ->
      let res =
        walk_cinnabar ~sim_world:cinnabar_runner
          ~from:("CinnabarIsland_PokemonCenter_1F", 11, 2, Direction.North)
          (cinnabar_pc_to_nurse ())
      in
      assert_sim_ends cinnabar_runner res (7, 4) Direction.North );
    ( "Cinnabar PC to nurse still reaches the nurse when Bill is present"
    >:: fun _ ->
      let res =
        walk_cinnabar ~sim_world:cinnabar_with_bill
          ~from:("CinnabarIsland_PokemonCenter_1F", 11, 2, Direction.North)
          (cinnabar_pc_to_nurse ())
      in
      assert_sim_ends cinnabar_with_bill res (7, 4) Direction.North );
    ( "Cinnabar door to Bill reaches (10, 5) east when Bill is present"
    >:: fun _ ->
      let res =
        walk_cinnabar ~sim_world:cinnabar_with_bill
          ~from:("CinnabarIsland", 14, 12, Direction.South)
          (cinnabar_door_to_bill ())
      in
      assert_sim_ends cinnabar_with_bill res (10, 5) Direction.East );
  ]

let () = run_test_tt_main ("scene_removed_people" >::: tests)

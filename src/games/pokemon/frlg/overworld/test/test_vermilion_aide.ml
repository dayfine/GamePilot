(* From Vermilion's Center to the ferry sailor, past Oak's aide at (25, 7), who
   is gone on the visits after the talk with him: the walk is planned with him
   there, and ends above the sailor whether he stands or not. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Frlg_steps = Frlg_overworld.Frlg_steps
module Scene_only_people = Frlg_overworld.Scene_only_people
module Sim = Overworld_sim

let vermilion ~hidden =
  world ~edge_stalls:false ~rock_stairs ~hidden [ "VermilionCity" ]

let with_aide = vermilion ~hidden:Scene_only_people.hidden

let without_aide =
  vermilion ~hidden:(fun o ->
      Scene_only_people.hidden o
      || o.hide_flag = Some "FLAG_HIDE_VERMILION_CITY_OAKS_AIDE")

let center w = place w "VermilionCity" 15 7

let above_sailor : Pokemon_engine.Pose.grid =
  {
    map = "VermilionCity";
    tiles = [ { x = 24; y = 32 } ];
    facing = Some Direction.South;
  }

(* Walks to the sailor as planned with the aide there, on [sim_world]. *)
let walk_to_sailor sim_world =
  let sim = Sim.create sim_world (center sim_world) Direction.South in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world = with_aide;
      gait = Walking;
      flee = Sim.flee sim;
      fight_trainer = (fun () -> Sim.flee sim ());
      watch_trainers = false;
      walked = Frlg_overworld.Walked_trail.create ();
      delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
      log = ignore;
    }
  in
  let from = center with_aide in
  let walked =
    Sim.run sim (fun () ->
        Frlg_overworld.Route_target.plan with_aide ~from
          ~facing:(Some Direction.South) above_sailor
        |> Result.get_ok
        |> Frlg_overworld.Route_walk.walk walker
             { place = from; facing = Some Direction.South })
  in
  (sim, walked)

let assert_ends_above_sailor sim_world =
  let sim, walked = walk_to_sailor sim_world in
  assert_that walked is_ok;
  assert_that sim.Sim.place
    (equal_to ~printer:(place_text sim_world)
       (place sim_world "VermilionCity" 24 32))

let tests =
  [
    ( "a person who can be gone is no wall" >:: fun _ ->
      assert_that
        (Frlg_steps.held_at with_aide
           (place with_aide "VermilionCity" 24 7)
           Direction.East)
        (equal_to ~printer:string_of_bool false) );
    ( "to the sailor, the aide there" >:: fun _ ->
      assert_ends_above_sailor with_aide );
    ( "to the sailor, the aide gone" >:: fun _ ->
      assert_ends_above_sailor without_aide );
  ]

let () = run_test_tt_main ("vermilion_aide" >::: tests)

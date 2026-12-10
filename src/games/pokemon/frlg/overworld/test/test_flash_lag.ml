(* A wild battle part-way through an open leg on the console: console B's
   capture shows the battle's flash later after the step that set it off than
   mGBA does (runs 2026-12-10-12-icefall-hm07-testing-1, a battle 1024 ms into
   "north 8" reckoned 6 tiles in, walked 5; 2026-12-10-02-shiny-paras-testing-1,
   800 ms into "north 9" reckoned 4, walked 3). Reckoned a tile too far, the
   leg walked on came up a tile short. Walked on the overworld sim of Route 1's
   grass, running, the flash seen [lag_ms] late. *)

open OUnit2
open Matchers
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let w = mgba_world [ "Route1" ]
let from = place w "Route1" 11 7

let goal : Pokemon_engine.Pose.grid =
  { map = "Route1"; tiles = [ { x = 19; y = 7 } ]; facing = None }

let legs () =
  Result.get_ok
    (Frlg_overworld.Route_target.plan w ~from ~facing:(Some East) goal)

(* The battle on the leg's [battle_step]th step, its flash [lag_ms] late; the
   walker reckons with [flash_delay_ms]. Where the walk ends. *)
let walk ~lag_ms ~flash_delay_ms ~battle_step =
  let faults =
    {
      Sim.no_faults with
      step = (fun n _ -> if n = battle_step then Sim.Wild_battle else Sim.Walks);
      battle_seen_late_ms = lag_ms;
    }
  in
  let sim = Sim.create ~faults w from Grid_geometry.Direction.East in
  let walker : Frlg_overworld.Route_walk.t =
    {
      world = w;
      gait = Running;
      flee = Sim.flee sim;
      fight_trainer = (fun () -> Sim.flee sim ());
      watch_trainers = false;
      walked = Frlg_overworld.Walked_trail.create ();
      delays =
        {
          (Frlg_overworld.Walk_interrupts.delays ~console:false) with
          flash_ms = flash_delay_ms;
        };
      log = ignore;
    }
  in
  ignore
    (Sim.run sim (fun () ->
         Frlg_overworld.Route_walk.walk walker
           { place = from; facing = Some East }
           (legs ())));
  sim.place

let at p = equal_to ~printer:(place_text w) p
let target = place w "Route1" 19 7
let mgba = Frlg_overworld.Walk_interrupts.wild_flash_delay_ms ~console:false
let console = Frlg_overworld.Walk_interrupts.wild_flash_delay_ms ~console:true

(* The console's flash, about 130 ms later than mGBA's. *)
let console_lag_ms = 140

let cases =
  List.concat_map
    (fun battle_step ->
      [
        ( Printf.sprintf "mGBA, a battle on step %d: the leg's end" battle_step
        >:: fun _ ->
          assert_that
            (walk ~lag_ms:0 ~flash_delay_ms:mgba ~battle_step)
            (at target) );
        ( Printf.sprintf "the console, a battle on step %d: the leg's end"
            battle_step
        >:: fun _ ->
          assert_that
            (walk ~lag_ms:console_lag_ms ~flash_delay_ms:console ~battle_step)
            (at target) );
        ( Printf.sprintf
            "the console reckoned as mGBA, a battle on step %d: short"
            battle_step
        >:: fun _ ->
          let ended =
            walk ~lag_ms:console_lag_ms ~flash_delay_ms:mgba ~battle_step
          in
          assert_bool (place_text w ended) (ended.tile.x < target.tile.x) );
      ])
    [ 2; 4; 6 ]

let () = run_test_tt_main ("flash_lag" >::: cases)

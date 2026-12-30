(* A wild battle part-way through an open leg on the console: console B's
   capture shows the battle's flash later after the step that set it off than
   mGBA does (runs 2026-12-10-12-icefall-hm07-testing-1, a battle 1024 ms into
   "north 8" reckoned 6 tiles in, walked 5; 2026-12-10-02-shiny-paras-testing-1,
   800 ms into "north 9" reckoned 4, walked 3). Reckoned a tile too far, the
   leg walked on came up a tile short. Walked on the overworld sim of Route 1's
   grass, running, the flash seen [lag_ms] late. And down Sevault Canyon, a leg
   longer than the shots before and after it can count: a shot after the battle
   places the player where the timing is a tile off. And a battle the turn before
   a leg sets off, no tile of it walked. *)

open OUnit2
open Matchers
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim

let canyon = "SevenIsland_SevaultCanyon"
let w = mgba_world [ "Route1"; canyon ]

(* One straight leg on [map]. *)
type route = {
  map : string;
  from : Grid_maps.Connected_maps.place;
  target : Grid_maps.Connected_maps.place;
  facing : Grid_geometry.Direction.t;
}

let east_8 =
  {
    map = "Route1";
    from = place w "Route1" 11 7;
    target = place w "Route1" 19 7;
    facing = East;
  }

let south_10 =
  {
    map = canyon;
    from = place w canyon 15 26;
    target = place w canyon 15 36;
    facing = South;
  }

let legs route =
  let goal : Pokemon_engine.Pose.grid =
    { map = route.map; tiles = [ route.target.tile ]; facing = None }
  in
  Result.get_ok
    (Frlg_overworld.Route_target.plan w ~from:route.from
       ~facing:(Some route.facing) goal)

(* A battle on each of the leg's [battle_steps], its flash [lag_ms] late; the
   walker reckons with [flash_delay_ms], and with [shows_map] counts tiles on
   the screen. [prepare] scripts the sim further. Where the walk ends. *)
let walk ?shows_map ?(prepare = ignore) ?(route = east_8) ~lag_ms
    ~flash_delay_ms battle_steps =
  let faults =
    {
      Sim.no_faults with
      step =
        (fun n _ ->
          if List.mem n battle_steps then Sim.Wild_battle else Sim.Walks);
      battle_seen_late_ms = lag_ms;
    }
  in
  let sim = Sim.create ~faults ?shows_map w route.from route.facing in
  prepare sim;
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
           { place = route.from; facing = Some route.facing }
           (legs route)));
  sim.place

let at p = equal_to ~printer:(place_text w) p
let target = east_8.target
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
            (walk ~lag_ms:0 ~flash_delay_ms:mgba [ battle_step ])
            (at target) );
        ( Printf.sprintf "the console, a battle on step %d: the leg's end"
            battle_step
        >:: fun _ ->
          assert_that
            (walk ~lag_ms:console_lag_ms ~flash_delay_ms:console [ battle_step ])
            (at target) );
        ( Printf.sprintf
            "the console reckoned as mGBA, a battle on step %d: short"
            battle_step
        >:: fun _ ->
          let ended =
            walk ~lag_ms:console_lag_ms ~flash_delay_ms:mgba [ battle_step ]
          in
          assert_bool (place_text w ended) (ended.tile.x < target.tile.x) );
      ])
    [ 2; 4; 6 ]

let counted =
  List.map
    (fun battle_step ->
      Printf.sprintf
        "south 10 reckoned a tile too far, a battle on step %d: placed by the \
         screen"
        battle_step
      >:: fun _ ->
      assert_that
        (walk ~shows_map:true ~route:south_10 ~lag_ms:console_lag_ms
           ~flash_delay_ms:mgba [ battle_step ])
        (at south_10.target))
    [ 2; 4; 5 ]

(* The second battle is 8 tiles from the leg's start, too far to count from
   there, and 5 from the first. *)
let counted_twice =
  "south 10, battles on steps 3 and 8: the second counted from the first"
  >:: fun _ ->
  assert_that
    (walk ~shows_map:true ~route:south_10 ~lag_ms:console_lag_ms
       ~flash_delay_ms:mgba [ 3; 8 ])
    (at south_10.target)

(* Every pixel at a third of its distance from [flash_gray]: the map in a
   flash. *)
let flash_gray = 90

let dimmed = function
  | Wire.Gray_pixels ({ pixels; _ } as shot) ->
      let dim c = flash_gray + ((Char.code c - flash_gray) / 3) in
      Wire.Gray_pixels
        { shot with pixels = String.map (fun c -> Char.chr (dim c)) pixels }
  | probe -> probe

(* The first turn tap sets off a battle, its flash showing from 300 ms after
   the tap for 250 ms, the map dimmed in it; the battle's screen comes later. *)
let battle_on_first_turn (sim : Sim.t) =
  let react = sim.screen.react and more_probes = sim.screen.more_probes in
  let set_off = ref false in
  sim.screen.more_probes <-
    (fun ~subscribed -> function
      | Scripted_screen.Flash ->
          more_probes ~subscribed Scripted_screen.Overworld
          |> List.map (fun (id, probe) -> (id, dimmed probe))
      | screen -> more_probes ~subscribed screen);
  sim.screen.react <-
    (fun screen p ->
      react screen p;
      if sim.turn_taps = 1 && not !set_off then (
        set_off := true;
        sim.battle <- true;
        sim.free_at <- max_int;
        List.iter
          (fun (after_ms, shown) ->
            Scripted_screen.show screen ~at_ms:(p.at_ms + after_ms) shown)
          [ (300, Scripted_screen.Flash); (550, Overworld); (3700, Battle) ]))

(* Run 2026-12-30-372-moltres-front-testing-1: the turn before Mt. Ember's
   "north 4" set off a battle, and the shot the leg was counted from was taken
   in its flash. No tile was walked, and the walk went on as if all were. *)
let battle_on_turn =
  "a battle set off by the turn before the leg: the whole leg walked"
  >:: fun _ ->
  let east_4 = { east_8 with target = place w "Route1" 15 7; facing = South } in
  assert_that
    (walk ~shows_map:true ~prepare:battle_on_first_turn ~route:east_4 ~lag_ms:0
       ~flash_delay_ms:mgba [])
    (at east_4.target)

let () =
  run_test_tt_main
    ("flash_lag" >::: cases @ counted @ [ counted_twice; battle_on_turn ])

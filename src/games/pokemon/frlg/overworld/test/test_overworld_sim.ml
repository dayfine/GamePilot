(* The overworld sim (Overworld_sim) on Pallet Town's and Route 1's maps: what
   its D-pad presses do to the player and the screen, as the fork's
   PokemonFRLG_OverworldSim_Tests check them, each fault hook once, and a
   planned walk (Route_walk) on it. The sim's screens are the recorded frames
   of Scripted_screen. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Sim = Overworld_sim
module S = Scripted_screen

let w =
  world
    [
      "PalletTown";
      "PalletTown_PlayersHouse_1F";
      "PalletTown_PlayersHouse_2F";
      "Route1";
      "ViridianCity";
    ]

let at map (x, y) = equal_to ~printer:(place_text w) (place w map x y)
let direction d = equal_to ~printer:Direction.name d
let count n = equal_to ~printer:string_of_int n
let screen s = equal_to ~printer:S.screen_name s

let press ?(b = false) button hold_ms =
  Wire.press ~hold_ms ~cooldown_ms:100
    (if b then [ button; Wire.B ] else [ button ])

let wait wait_ms = Wire.Wait { wait_ms }

(* A sim with the player on [map]'s [(x, y)] facing [facing], after
   [commands]. *)
let after ?faults ?(facing = Direction.South) (map, x, y) commands =
  let sim = Sim.create ?faults w (place w map x y) facing in
  Sim.run sim (fun () -> ignore (Effects.submit commands : Wire.batch_done));
  sim

let screen_now (sim : Sim.t) = S.screen_at sim.screen sim.screen.clock_ms
let pallet x y = ("PalletTown", x, y)
let house = ("PalletTown_PlayersHouse_1F", 4, 6)

let moves =
  [
    ( "a hold of two and a half walking tiles takes three" >:: fun _ ->
      let sim = after (pallet 12 2) [ press Wire.Down 667 ] in
      assert_that sim.place (at "PalletTown" (12, 5)) );
    ( "a hold through a turn loses a tile" >:: fun _ ->
      let sim = after ~facing:North (pallet 12 2) [ press Wire.Down 667 ] in
      assert_that sim.place (at "PalletTown" (12, 4)) );
    ( "B held runs a tile per 133 ms" >:: fun _ ->
      let sim = after (pallet 12 2) [ press ~b:true Wire.Down 333 ] in
      assert_that sim.place (at "PalletTown" (12, 5)) );
    ( "a ledge hop lands two tiles on" >:: fun _ ->
      let sim = after ("Route1", 4, 3) [ press Wire.Down 600 ] in
      assert_that sim.place (at "Route1" (4, 6)) );
    ( "a wall keeps the player on their tile" >:: fun _ ->
      let sim = after (pallet 14 9) [ press Wire.Down 667 ] in
      assert_that sim.place (at "PalletTown" (14, 9)) );
    ( "a turn tap only turns the player" >:: fun _ ->
      let sim = after ~facing:North (pallet 12 2) [ press Wire.Down 40 ] in
      assert_that sim.facing (direction South) );
    ( "a step tap facing its way takes one step" >:: fun _ ->
      let sim = after (pallet 12 2) [ press Wire.Down 66 ] in
      assert_that sim.place (at "PalletTown" (12, 3)) );
    ( "a step tap inside the last one's lockout is ignored" >:: fun _ ->
      let sim =
        after (pallet 12 2) [ press Wire.Down 66; press Wire.Down 66 ]
      in
      assert_that sim.place (at "PalletTown" (12, 3)) );
  ]

let screens =
  [
    ( "a sign walked into going north speaks" >:: fun _ ->
      let sim =
        after ~facing:North (pallet 9 13) [ press Wire.Up 667; wait 1000 ]
      in
      assert_that (screen_now sim) (screen S.Dialog) );
    ( "B closes the sign's message" >:: fun _ ->
      let sim =
        after ~facing:North (pallet 9 13)
          [ press Wire.Up 667; wait 1000; press Wire.B 160; wait 1000 ]
      in
      assert_that (screen_now sim) (screen S.Overworld) );
    ( "a hold onto the exit mat warps out of the house" >:: fun _ ->
      let sim = after house [ press Wire.Down 667 ] in
      assert_that sim.place (at "PalletTown" (6, 8)) );
    ( "a warp's fade shows black" >:: fun _ ->
      let sim = after house [ press Wire.Down 667; wait 300 ] in
      assert_that (screen_now sim) (screen S.Black) );
    ( "the new map shows after the fade" >:: fun _ ->
      let sim = after house [ press Wire.Down 667; wait 1500 ] in
      assert_that (screen_now sim) (screen S.Overworld) );
  ]

(* A wild battle, of [battle], on the first step. *)
let battle_on n battle =
  { Sim.no_faults with step = (fun k _ -> if k = n then battle else Sim.Walks) }

let faults =
  [
    ( "a dropped turn tap leaves the player facing the old way" >:: fun _ ->
      let faults = { Sim.no_faults with drops_turn_tap = (fun n -> n = 1) } in
      let sim =
        after ~faults ~facing:North (pallet 12 2) [ press Wire.Down 40 ]
      in
      assert_that sim.facing (direction North) );
    ( "a dead warp leaves the player before it" >:: fun _ ->
      let faults = { Sim.no_faults with warp = (fun _ -> Sim.Dead_warp) } in
      let sim = after ~faults house [ press Wire.Down 667 ] in
      assert_that sim.place (at "PalletTown_PlayersHouse_1F" (4, 8)) );
    ( "a wild battle on a step stops the hold there" >:: fun _ ->
      let faults =
        {
          Sim.no_faults with
          step = (fun n _ -> if n = 2 then Sim.Wild_battle else Sim.Walks);
        }
      in
      let sim = after ~faults (pallet 12 2) [ press Wire.Down 1000 ] in
      assert_that sim.place (at "PalletTown" (12, 4)) );
    ( "a wild battle flashes 300 ms into its step" >:: fun _ ->
      let sim =
        after
          ~faults:(battle_on 1 Sim.Wild_battle)
          (pallet 12 2)
          [ press Wire.Down 1000 ]
      in
      assert_that (S.screen_at sim.screen 330) (screen S.Flash) );
    ( "a battle with its flash missed shows a faint flash" >:: fun _ ->
      let sim =
        after
          ~faults:(battle_on 1 Sim.Wild_battle_flash_missed)
          (pallet 12 2)
          [ press Wire.Down 1000 ]
      in
      assert_that (S.screen_at sim.screen 330) (screen S.Faint_flash) );
    ( "a battle with its flash missed still shows its screen" >:: fun _ ->
      let sim =
        after
          ~faults:(battle_on 1 Sim.Wild_battle_flash_missed)
          (pallet 12 2)
          [ press Wire.Down 1000; wait 4000 ]
      in
      assert_that (screen_now sim) (screen S.Battle) );
    ( "a battle on a ledge hop flashes after its landing" >:: fun _ ->
      let sim =
        after
          ~faults:(battle_on 2 Sim.Wild_battle)
          ("Route1", 4, 3)
          [ press Wire.Down 1000 ]
      in
      assert_that (S.screen_at sim.screen 850) (screen S.Flash) );
    ( "a late fade keeps the screen black" >:: fun _ ->
      let faults = { Sim.no_faults with late_fade_ms = 1500 } in
      let sim = after ~faults house [ press Wire.Down 667; wait 1500 ] in
      assert_that (screen_now sim) (screen S.Black) );
    ( "a slow fade-in takes no input" >:: fun _ ->
      let faults = { Sim.no_faults with fade_in_ms = 1000 } in
      let sim =
        after ~faults house
          [ press Wire.Down 667; wait 1500; press Wire.Down 400 ]
      in
      assert_that sim.place (at "PalletTown" (6, 8)) );
    ( "a connection stall leaves the player two tiles short" >:: fun _ ->
      let clean =
        after ~facing:North (pallet 12 2) [ press ~b:true Wire.Up 1000 ]
      in
      let faults =
        { Sim.no_faults with connection_stall_tiles = (fun _ _ -> 2) }
      in
      let stalled =
        after ~faults ~facing:North (pallet 12 2) [ press ~b:true Wire.Up 1000 ]
      in
      assert_that stalled.steps (count (clean.steps - 2)) );
    ( "an overshot turn tap steps through a walk_into door" >:: fun _ ->
      let faults =
        { Sim.no_faults with overshoots_turn_tap = (fun n -> n = 1) }
      in
      let sim = after ~faults ~facing:South (pallet 6 8) [ press Wire.Up 40 ] in
      assert_that sim.warps (count 1);
      assert_that sim.place (at "PalletTown_PlayersHouse_1F" (4, 8)) );
    ( "an extra step on a hold steps through a walk_into door" >:: fun _ ->
      let faults =
        { Sim.no_faults with extra_step_on_hold = (fun n -> n = 1) }
      in
      let sim =
        after ~faults ~facing:North (pallet 6 10) [ press Wire.Up 400 ]
      in
      assert_that sim.warps (count 1);
      assert_that sim.place (at "PalletTown_PlayersHouse_1F" (4, 8)) );
  ]

(* Walks the planned legs from [from] facing [facing] to [goal] on the sim. *)
let walk_on_sim ~from:(map, x, y) ~facing goal =
  let from = place w map x y in
  let sim = Sim.create w from facing in
  let legs =
    Result.get_ok
      (Frlg_overworld.Route_target.plan w ~from ~facing:(Some facing) goal)
  in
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
          legs)
  in
  (sim, walked)

let goal map (x, y) : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing = None }

let walks =
  [
    ( "a walk out of the house ends on the target" >:: fun _ ->
      let sim, _ =
        walk_on_sim ~from:house ~facing:North (goal "Route1" (10, 30))
      in
      assert_that sim.place (at "Route1" (10, 30)) );
    ( "the walker reckons the walk done" >:: fun _ ->
      let _, walked =
        walk_on_sim ~from:house ~facing:North (goal "Route1" (10, 30))
      in
      assert_that walked is_ok );
    ( "a walk out of the house takes one warp" >:: fun _ ->
      let sim, _ =
        walk_on_sim ~from:house ~facing:North (goal "Route1" (10, 30))
      in
      assert_that sim.warps (count 1) );
  ]

let () =
  run_test_tt_main
    ("overworld_sim"
    >::: [
           "moves" >::: moves;
           "screens" >::: screens;
           "faults" >::: faults;
           "walks" >::: walks;
         ])

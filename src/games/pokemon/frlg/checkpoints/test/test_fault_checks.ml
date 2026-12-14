(* Unit tests for Repel_budget and Trainer_sight_check. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world

let w =
  world
    [
      "PalletTown";
      "Route1";
      "MtMoon_1F";
      "PokemonTower_1F";
      "PokemonTower_3F";
      "ThreeIsland_BondBridge";
    ]

let step_to p : Grid_maps.Connected_maps.place Grid_planning.Leg.step =
  Grid_planning.Leg.plain_step p Direction.South

let repeat n x = List.init n (fun _ -> x)
let count n = equal_to ~printer:string_of_int n

let repel_tests =
  let open_tile = place w "PalletTown" 12 2 in
  let grass_tile = place w "Route1" 12 39 in
  let water_tile = place w "ThreeIsland_BondBridge" 36 5 in
  let cave_tile = place w "MtMoon_1F" 5 6 in
  let tower_1f = place w "PokemonTower_1F" 10 15 in
  let tower_3f = place w "PokemonTower_3F" 4 10 in
  [
    ( "steps_of_item matches repel slugs" >:: fun _ ->
      assert_equal (Some 100) (Repel_budget.steps_of_item "repel");
      assert_equal (Some 200) (Repel_budget.steps_of_item "super-repel");
      assert_equal (Some 250) (Repel_budget.steps_of_item "max-repel");
      assert_equal None (Repel_budget.steps_of_item "potion") );
    ( "is_wild_tile distinguishes open, grass, water, cave, and tower floors"
    >:: fun _ ->
      assert_bool "PalletTown open is not wild"
        (not (Repel_budget.is_wild_tile w open_tile));
      assert_bool "Route1 grass is wild"
        (Repel_budget.is_wild_tile w grass_tile);
      assert_bool "BondBridge water is wild"
        (Repel_budget.is_wild_tile w water_tile);
      assert_bool "MtMoon_1F floor is wild"
        (Repel_budget.is_wild_tile w cave_tile);
      assert_bool "PokemonTower_1F is not wild"
        (not (Repel_budget.is_wild_tile w tower_1f));
      assert_bool "PokemonTower_3F is wild"
        (Repel_budget.is_wild_tile w tower_3f) );
    ( "repel (100) covers 100 mixed steps with 0 unrepelled" >:: fun _ ->
      let steps =
        repeat 40 (step_to open_tile)
        @ repeat 30 (step_to grass_tile)
        @ repeat 20 (step_to water_tile)
        @ repeat 10 (step_to cave_tile)
      in
      let r =
        Repel_budget.advance (Repel_budget.Active 100) ~world:w
          ~fight_wild:false steps
      in
      assert_equal (Repel_budget.Active 0) r.state;
      assert_that r.unrepelled (count 0);
      assert_equal None r.first_tile );
    ( "repel expiry flags exact unrepelled wild count and first tile"
    >:: fun _ ->
      let steps =
        repeat 98 (step_to open_tile)
        @ repeat 2 (step_to grass_tile)
        @ [ step_to open_tile; step_to grass_tile; step_to cave_tile ]
      in
      let r =
        Repel_budget.advance (Repel_budget.Active 100) ~world:w
          ~fight_wild:false steps
      in
      assert_equal (Repel_budget.Active 0) r.state;
      assert_that r.unrepelled (count 2);
      assert_equal (Some (place_text w grass_tile)) r.first_tile );
    ( "super-repel (200) countdown and refresh reset budget" >:: fun _ ->
      let r1 =
        Repel_budget.advance (Repel_budget.Active 200) ~world:w
          ~fight_wild:false
          (repeat 150 (step_to grass_tile))
      in
      assert_equal (Repel_budget.Active 50) r1.state;
      assert_that r1.unrepelled (count 0);
      let r2 =
        Repel_budget.advance (Repel_budget.Active 200) ~world:w
          ~fight_wild:false
          (repeat 200 (step_to cave_tile))
      in
      assert_equal (Repel_budget.Active 0) r2.state;
      assert_that r2.unrepelled (count 0) );
    ( "fight_wild = true does not flag expired repel" >:: fun _ ->
      let r =
        Repel_budget.advance (Repel_budget.Active 0) ~world:w ~fight_wild:true
          (repeat 5 (step_to grass_tile))
      in
      assert_that r.unrepelled (count 0) );
  ]

let planned_stub ~fight_trainers : Sim_walk.planned =
  {
    world = w;
    place = place w "ThreeIsland_BondBridge" 10 10;
    faces = Some South;
    legs = [];
    target =
      {
        map = "ThreeIsland_BondBridge";
        tiles = [ { x = 10; y = 10 } ];
        facing = None;
      };
    declared = None;
    fight_trainers;
    fight_wild = false;
  }

let trainer_sight_tests =
  let stationary_tile = place w "ThreeIsland_BondBridge" 67 10 in
  let spinner_tile = place w "ThreeIsland_BondBridge" 36 5 in
  let wanderer_tile = place w "ThreeIsland_BondBridge" 25 10 in
  let safe_tile = place w "PalletTown" 12 2 in
  [
    ( "stationary trainer hit flagged when fight_trainers = false" >:: fun _ ->
      let hits =
        Trainer_sight_check.check
          (planned_stub ~fight_trainers:false)
          [ step_to stationary_tile ]
      in
      assert_that (List.length hits) (count 1) );
    ( "spinner trainer hit flagged when fight_trainers = false" >:: fun _ ->
      let hits =
        Trainer_sight_check.check
          (planned_stub ~fight_trainers:false)
          [ step_to spinner_tile ]
      in
      assert_that (List.length hits) (count 1) );
    ( "wanderer trainer hit flagged when fight_trainers = false" >:: fun _ ->
      let hits =
        Trainer_sight_check.check
          (planned_stub ~fight_trainers:false)
          [ step_to wanderer_tile ]
      in
      assert_that (List.length hits) (count 1) );
    ( "trainer hits ignored when fight_trainers = true" >:: fun _ ->
      let hits =
        Trainer_sight_check.check
          (planned_stub ~fight_trainers:true)
          [
            step_to stationary_tile; step_to spinner_tile; step_to wanderer_tile;
          ]
      in
      assert_that (List.length hits) (count 0) );
    ( "unseen tile produces no hit" >:: fun _ ->
      let hits =
        Trainer_sight_check.check
          (planned_stub ~fight_trainers:false)
          [ step_to safe_tile ]
      in
      assert_that (List.length hits) (count 0) );
  ]

let () =
  run_test_tt_main
    ("fault_checks"
    >::: [
           "repel_budget" >::: repel_tests;
           "trainer_sight_check" >::: trainer_sight_tests;
         ])

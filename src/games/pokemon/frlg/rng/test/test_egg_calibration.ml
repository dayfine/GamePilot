(* Egg_calibration: a miss's nearest pair moves each side's offsets on its
   own; the aimed seed moves advances, another seed moves the boot offset by
   the two table delays. *)

open OUnit2
open Matchers
open Frlg_rng

type side = Egg_calibration.side = { boot_offset_ms : int; ingame_offset : int }
[@@deriving test_matcher, show]

let st seed advance = Rng_state.of_seed ~seed ~advance Any

(* Table delays: seed 0x10 at 30000 ms, 0x20 at 30017 ms. *)
let delay_of = function 0x10 -> Some 30000 | 0x20 -> Some 30017 | _ -> None

let target : Egg_target.t =
  {
    held = st 0x10 1000;
    pickup = st 0x20 3000;
    pid = 0;
    shiny = Star;
    shiny_advances = [ 3000 ];
  }

let hit ~held ~pickup : Egg_miss_search.hit =
  let egg = Egg_search.generate ~held ~pickup in
  {
    held;
    pickup;
    egg;
    held_delta = held.advance - target.held.advance;
    pickup_delta = pickup.advance - target.pickup.advance;
    shiny = Normal;
  }

let side boot_offset_ms ingame_offset = { boot_offset_ms; ingame_offset }
let is_side expected = equal_to ~printer:show_side expected

(* Held 12 late, pickup 30 early, both on their aimed seeds. *)
let aimed =
  Egg_calibration.of_hit ~delay_of target
    (hit ~held:(st 0x10 1012) ~pickup:(st 0x20 2970))

(* Held on the later seed, pickup on the earlier one. *)
let other_seed =
  Egg_calibration.of_hit ~delay_of target
    (hit ~held:(st 0x20 900) ~pickup:(st 0x10 3500))

let tests =
  [
    ( "held 12 advances late: wait 12 fewer" >:: fun _ ->
      assert_that aimed.held (is_side (side 0 (-12))) );
    ( "pickup 30 advances early: wait 30 more" >:: fun _ ->
      assert_that aimed.pickup (is_side (side 0 30)) );
    ( "held on the later seed: press 17 ms earlier" >:: fun _ ->
      assert_that other_seed.held (is_side (side (-17) 0)) );
    ( "pickup on the earlier seed: press 17 ms later" >:: fun _ ->
      assert_that other_seed.pickup (is_side (side 17 0)) );
    ( "a seed off the table moves nothing" >:: fun _ ->
      assert_that
        (Egg_calibration.side_change ~delay_of ~aimed:target.held
           ~landed:(st 0x99 1000))
        (is_side Egg_calibration.zero) );
    ( "add sums each offset" >:: fun _ ->
      assert_that
        (Egg_calibration.add (side 5 (-40)) (side 0 30))
        (match_side
           ~boot_offset_ms:(equal_to ~printer:string_of_int 5)
           ~ingame_offset:(equal_to ~printer:string_of_int (-10))) );
    ( "format_side shows both offsets before and after" >:: fun _ ->
      assert_that
        (Egg_calibration.format_side "pickup" ~before:(side 5 (-40))
           ~after:(side 5 (-10)))
        (equal_to ~printer:Fun.id
           "pickup boot_offset_ms 5 -> 5, ingame_offset -40 -> -10") );
  ]

let () = run_test_tt_main ("egg_calibration" >::: tests)

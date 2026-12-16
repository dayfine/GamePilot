(* The egg RNG plan: decoding, the pinned seeds, the target's two timings and
   the seed table's window. *)

open OUnit2
open Matchers
open Frlg_actions
module EH = Frlg_rng.Egg_calibration_histories

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let decode json =
  Egg_rng_plan.decode ~fallback ~default_frame_model:"switch" (obj json)

let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let string = equal_to ~printer:Fun.id
let pair = equal_to ~printer:(fun (a, b) -> Printf.sprintf "(%d, %d)" a b)
let show_seed = function None -> "none" | Some s -> Printf.sprintf "%04X" s
let seed = equal_to ~printer:show_seed

let decoded json f =
  match decode json with
  | Ok p -> f p
  | Error _ -> assert_failure ("does not decode: " ^ json)

let pickup = {|{"phase": "pickup", "compatibility": "medium"}|}

let decode_tests =
  [
    ( "the phase is read" >:: fun _ ->
      decoded pickup (fun p ->
          assert_that (p.phase = Egg_rng_plan.Pickup) (bool true)) );
    ( "the compatibility is read" >:: fun _ ->
      decoded pickup (fun p ->
          assert_that (p.compatibility = Frlg_rng.Egg_search.Medium) (bool true))
    );
    ( "the held advances default to 600-4000" >:: fun _ ->
      decoded pickup (fun p -> assert_that p.held_advances (pair (600, 4000)))
    );
    ( "the pickup advances default to 2000-6000" >:: fun _ ->
      decoded pickup (fun p ->
          assert_that p.pickup_advances (pair (2000, 6000))) );
    ( "the Switch reads the Switch seed table" >:: fun _ ->
      decoded pickup (fun p ->
          assert_that p.seeds (string "rng_seeds_switch_fr_eng.json")) );
    ( "the egg species defaults to egg" >:: fun _ ->
      decoded pickup (fun p -> assert_that p.species (string "egg")) );
    ( "rare candies default to 5" >:: fun _ ->
      decoded pickup (fun p -> assert_that p.rare_candies (int 5)) );
    ( "the hatch's max_steps is read" >:: fun _ ->
      decoded {|{"phase": "hatch", "max_steps": 300}|} (fun p ->
          assert_that p.hatch_steps (int 300)) );
    ( "the hatch's steps default to the ride's" >:: fun _ ->
      decoded {|{"phase": "hatch"}|} (fun p ->
          assert_that p.hatch_steps (int Egg_hatch_ride.default_max_steps)) );
    ( "an unknown phase does not decode" >:: fun _ ->
      assert_that (decode {|{"phase": "boil"}|}) is_error );
    ( "an unknown compatibility does not decode" >:: fun _ ->
      assert_that
        (decode {|{"phase": "held", "compatibility": "great"}|})
        is_error );
    ( "a range with min over max does not decode" >:: fun _ ->
      assert_that
        (decode {|{"phase": "held", "held_advances": [9, 1]}|})
        is_error );
  ]

let seed_pin_tests =
  [
    ( "a held seed is read as hex" >:: fun _ ->
      decoded {|{"phase": "pickup", "held_seed": "A91A"}|} (fun p ->
          assert_that p.held_seed (seed (Some 0xA91A))) );
    ( "an unset pickup seed is none" >:: fun _ ->
      decoded {|{"phase": "pickup", "held_seed": "A91A"}|} (fun p ->
          assert_that p.pickup_seed (seed None)) );
    ( "a seed that is not hex does not decode" >:: fun _ ->
      assert_that (decode {|{"phase": "pickup", "held_seed": "XYZ"}|}) is_error
    );
    ( "a seed past 16 bits does not decode" >:: fun _ ->
      assert_that
        (decode {|{"phase": "pickup", "pickup_seed": "1FFFF"}|})
        is_error );
    ( "a pin keeps the range to its seed" >:: fun _ ->
      match Egg_seed_pin.range ~seeds:[| 1; 2; 3 |] (Some 2) (10, 20) with
      | Ok r -> assert_that r.seeds (elements_are [ int 2 ])
      | Error e -> assert_failure e );
    ( "no pin searches every seed" >:: fun _ ->
      match Egg_seed_pin.range ~seeds:[| 1; 2; 3 |] None (10, 20) with
      | Ok r -> assert_that r.seeds (elements_are [ int 1; int 2; int 3 ])
      | Error e -> assert_failure e );
    ( "a pin outside the table is an error" >:: fun _ ->
      assert_that
        (Egg_seed_pin.range ~seeds:[| 1; 2; 3 |] (Some 9) (10, 20))
        is_error );
    ( "a pin outside the seed table has no target" >:: fun _ ->
      decoded {|{"phase": "pickup", "held_seed": "0001"}|} (fun p ->
          assert_that (Egg_rng_plan.target p) is_error) );
  ]

(* The console's save held A91A advance 594 (Egg_miss_search's console test):
   pinned there with the calibrated pickup seed 9177, the soonest shiny pickup
   for its PID low half BF4E is advance 16916. *)
let pinned_target_tests =
  [
    ( "a pinned plan aims at the save's egg" >:: fun _ ->
      decoded
        {|{"phase": "pickup", "tid": 15287, "sid": 51290, "held_seed": "A91A",
           "held_advances": [594, 594], "pickup_seed": "9177",
           "pickup_advances": [2000, 20000]}|}
        (fun p ->
          match Egg_rng_plan.target p with
          | Ok t ->
              assert_that
                (Frlg_rng.Egg_target.describe t.egg)
                (string
                   "held A91A advance 594, pickup 9177 advance 16916: PID \
                    4CA5BF4E, star")
          | Error e -> assert_failure e) );
  ]

let held_plan = lazy (Result.get_ok (decode {|{"phase": "held"}|}))

let held_target =
  lazy
    (match Egg_rng_plan.target (Lazy.force held_plan) with
    | Ok t -> t
    | Error e -> assert_failure e)

let in_range (low, high) n = low <= n && n <= high

let target_tests =
  [
    ( "the target is shiny" >:: fun _ ->
      assert_that
        ((Lazy.force held_target).egg.shiny
       <> Frlg_rng.Pokemon_generation.Normal)
        (bool true) );
    ( "the held advance is in its range" >:: fun _ ->
      assert_that
        (in_range (600, 4000) (Lazy.force held_target).egg.held.advance)
        (bool true) );
    ( "the pickup advance is in its range" >:: fun _ ->
      assert_that
        (in_range (2000, 6000) (Lazy.force held_target).egg.pickup.advance)
        (bool true) );
    ( "the held wait covers the load" >:: fun _ ->
      assert_that
        ((Lazy.force held_target).held_timings.ingame_delay_ms
       >= Frlg_rng.Rng_timings.egg_held_fixed_duration_ms)
        (bool true) );
    ( "the pickup wait covers the talk" >:: fun _ ->
      assert_that
        ((Lazy.force held_target).pickup_timings.ingame_delay_ms
       >= Frlg_rng.Rng_timings.egg_pickup_fixed_duration_ms)
        (bool true) );
    ( "the target is the same each time" >:: fun _ ->
      match Egg_rng_plan.target (Lazy.force held_plan) with
      | Ok again ->
          assert_that (again.egg = (Lazy.force held_target).egg) (bool true)
      | Error e -> assert_failure e );
  ]

let own_calibrations () =
  match Egg_rng_plan.side_model (Lazy.force held_plan) EH.Held with
  | Ok (_, own) -> own
  | Error e -> assert_failure e

let held_timings calibrations =
  match
    Egg_rng_plan.timings (Lazy.force held_plan) (Lazy.force held_target) EH.Held
      calibrations
  with
  | Ok t -> t
  | Error e -> assert_failure e

let later () = held_timings { (own_calibrations ()) with seed_offset = 3. }

let window () =
  match
    Egg_rng_plan.seed_window (Lazy.force held_plan)
      ~seed:(Lazy.force held_target).egg.held.seed ~radius:5
  with
  | Ok w -> w
  | Error e -> assert_failure e

let side_tests =
  [
    ( "the plan's own calibrations give the target's waits" >:: fun _ ->
      assert_that
        (held_timings (own_calibrations ())
        = (Lazy.force held_target).held_timings)
        (bool true) );
    ( "a later seed offset lengthens the title wait" >:: fun _ ->
      assert_that
        ((later ()).seed_delay_ms
       > (Lazy.force held_target).held_timings.seed_delay_ms)
        (bool true) );
    ( "a later seed offset keeps the in-game wait" >:: fun _ ->
      assert_that (later ()).ingame_delay_ms
        (int (Lazy.force held_target).held_timings.ingame_delay_ms) );
    ( "the window holds the seed at its position" >:: fun _ ->
      let values, position = window () in
      assert_that (List.nth values position)
        (int (Lazy.force held_target).egg.held.seed) );
    ( "the window is at most 11 rows" >:: fun _ ->
      assert_that (List.length (fst (window ())) <= 11) (bool true) );
  ]

let suite =
  "egg_rng_plan"
  >::: decode_tests @ seed_pin_tests @ pinned_target_tests @ target_tests
       @ side_tests

let () = run_test_tt_main suite

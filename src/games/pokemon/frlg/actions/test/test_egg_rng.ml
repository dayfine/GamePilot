(* Egg RNG: plan decoding, the target's two timings, the blind presses, and the
   held and pickup phases over fake game steps. *)

open OUnit2
open Matchers
open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let decode json =
  Egg_rng_plan.decode ~fallback ~default_frame_model:"switch" (obj json)

let int_pair = equal_to ~printer:(fun (a, b) -> Printf.sprintf "(%d, %d)" a b)

let test_decode_defaults _ =
  assert_that
    (decode {|{"phase": "pickup", "compatibility": "medium"}|})
    (is_ok_and_holds
       (all_of
          [
            field
              (fun (p : Egg_rng_plan.plan) -> p.phase)
              (equal_to Egg_rng_plan.Pickup);
            field
              (fun (p : Egg_rng_plan.plan) -> p.compatibility)
              (equal_to Frlg_rng.Egg_search.Medium);
            field
              (fun (p : Egg_rng_plan.plan) -> p.held_advances)
              (int_pair (600, 4000));
            field
              (fun (p : Egg_rng_plan.plan) -> p.pickup_advances)
              (int_pair (2000, 6000));
            field
              (fun (p : Egg_rng_plan.plan) -> p.seeds)
              (equal_to ~printer:Fun.id "rng_seeds_switch_fr_eng.json");
            field
              (fun (p : Egg_rng_plan.plan) -> p.species)
              (equal_to ~printer:Fun.id "egg");
          ]))

let test_decode_errors _ =
  assert_that (decode {|{"phase": "hatch"}|}) is_error;
  assert_that (decode {|{"phase": "held", "compatibility": "great"}|}) is_error;
  assert_that (decode {|{"phase": "held", "held_advances": [9, 1]}|}) is_error

let held_plan () = Result.get_ok (decode {|{"phase": "held"}|})

let test_target _ =
  let plan = held_plan () in
  let t = Result.get_ok (Egg_rng_plan.target plan) in
  assert_that t.egg.shiny (not_ (equal_to Frlg_rng.Pokemon_generation.Normal));
  assert_that t.egg.held.advance
    (is_between (module Int_ord) ~low:600 ~high:4000);
  assert_that t.egg.pickup.advance
    (is_between (module Int_ord) ~low:2000 ~high:6000);
  assert_that t.held_timings.ingame_delay_ms
    (ge (module Int_ord) Frlg_rng.Rng_timings.egg_held_fixed_duration_ms);
  assert_that t.pickup_timings.ingame_delay_ms
    (ge (module Int_ord) Frlg_rng.Rng_timings.egg_pickup_fixed_duration_ms);
  assert_that
    (Result.map
       (fun (again : Egg_rng_plan.target) -> again.egg)
       (Egg_rng_plan.target plan))
    (is_ok_and_holds (equal_to t.egg))

let timings : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 30000;
    csf_delay_ms = 3333;
    recap_delay_ms = 1450;
    teachy_delay_ms = 0;
    ingame_delay_ms = 20000;
  }

let held_wait = function
  | [ Wire.Wait { wait_ms }; Wire.Press { buttons = [ Wire.Left ]; _ } ] ->
      Some wait_ms
  | _ -> None

let pickup_lead = function
  | Wire.Press { buttons = [ Wire.Start ]; _ } :: Wire.Wait { wait_ms } :: _ ->
      Some wait_ms
  | _ -> None

let test_held_presses _ =
  assert_that
    (Egg_presses.held_presses timings)
    (matching ~msg:"a wait, then one step left" held_wait
       (equal_to ~printer:string_of_int 16000))

let test_pickup_presses _ =
  let pickup = Egg_presses.pickup_presses timings in
  assert_that pickup (size_is 9);
  assert_that pickup
    (matching ~msg:"Start, then the wait" pickup_lead
       (equal_to ~printer:string_of_int 8000))

let fake ~hatches ~shiny_on calls =
  let attempt = ref 0 in
  ({
     prepare = (fun () -> true);
     make_held = (fun () -> calls := "held" :: !calls);
     collect_egg =
       (fun () ->
         incr attempt;
         calls := "collect" :: !calls);
     hatch = (fun () -> hatches);
     shiny_at =
       (fun slot ->
         calls := Printf.sprintf "summary %d" slot :: !calls;
         !attempt = shiny_on);
     log = ignore;
   }
    : Egg_rng.game_steps)

let plan phase attempts = { (held_plan ()) with phase; attempts }
let outcome end_ attempts : Egg_rng.outcome = { end_; attempts }
let calls_are = equal_to ~printer:(String.concat "; ")

let run ?(hatches = true) ?(shiny_on = 0) ?(calls = ref []) ~party phase
    attempts =
  Egg_rng.run (fake ~hatches ~shiny_on calls) (plan phase attempts) ~party

let test_prep _ =
  assert_that (run ~party:2 Prep 1).end_ (equal_to Egg_rng.Prepared)

let test_held _ =
  let calls = ref [] in
  assert_that (run ~calls ~party:2 Held 5).end_ (equal_to Egg_rng.Held_made);
  assert_that !calls (calls_are [ "held" ])

let test_shiny_on_second _ =
  let calls = ref [] in
  assert_that
    (run ~shiny_on:2 ~calls ~party:2 Pickup 5)
    (equal_to (outcome Egg_rng.Shiny 2));
  assert_that (List.rev !calls)
    (calls_are [ "collect"; "summary 3"; "collect"; "summary 3" ])

let test_not_shiny _ =
  assert_that (run ~party:2 Pickup 3) (equal_to (outcome Egg_rng.Not_shiny 3))

let test_no_hatch _ =
  assert_that
    (run ~hatches:false ~shiny_on:1 ~party:2 Pickup 3)
    (equal_to (outcome Egg_rng.No_hatch 1))

let test_party_full _ =
  assert_that (run ~shiny_on:1 ~party:6 Pickup 3).end_
    (equal_to Egg_rng.Party_full)

let () =
  run_test_tt_main
    ("egg_rng"
    >::: [
           "decode: defaults" >:: test_decode_defaults;
           "decode: bad phase, compatibility or range" >:: test_decode_errors;
           "target: a shiny egg in both ranges, deterministic" >:: test_target;
           "held presses: the wait, then one step left" >:: test_held_presses;
           "pickup presses: Start held through the wait" >:: test_pickup_presses;
           "prep: prepared" >:: test_prep;
           "held: one held step" >:: test_held;
           "pickup: shiny on the second egg, slot 3" >:: test_shiny_on_second;
           "pickup: every egg plain" >:: test_not_shiny;
           "pickup: no hatch stops" >:: test_no_hatch;
           "pickup: party full" >:: test_party_full;
         ])

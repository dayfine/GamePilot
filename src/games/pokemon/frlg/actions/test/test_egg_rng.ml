(* Egg RNG: plan decoding, the target's two timings, the blind presses, and the
   held and pickup phases over fake game steps. *)

open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let decode json =
  Egg_rng_plan.decode ~fallback ~default_frame_model:"switch" (obj json)

let test_decode () =
  (match decode {|{"phase": "pickup", "compatibility": "medium"}|} with
  | Ok p ->
      check "phase" (p.phase = Egg_rng_plan.Pickup);
      check "compatibility" (p.compatibility = Frlg_rng.Egg_search.Medium);
      check "held default" (p.held_advances = (600, 4000));
      check "pickup default" (p.pickup_advances = (2000, 6000));
      check "switch seeds" (p.seeds = "rng_seeds_switch_fr_eng.json");
      check "egg species default" (p.species = "egg")
  | Error _ -> check "decode" false);
  check "bad phase" (Result.is_error (decode {|{"phase": "boil"}|}));
  (match decode {|{"phase": "hatch", "max_steps": 300}|} with
  | Ok p ->
      check "hatch steps" (p.phase = Egg_rng_plan.Hatch && p.hatch_steps = 300)
  | Error _ -> check "hatch decodes" false);
  check "bad compatibility"
    (Result.is_error (decode {|{"phase": "held", "compatibility": "great"}|}));
  check "bad range"
    (Result.is_error (decode {|{"phase": "held", "held_advances": [9, 1]}|}))

let test_target () =
  let plan = Result.get_ok (decode {|{"phase": "held"}|}) in
  match Egg_rng_plan.target plan with
  | Error e ->
      Printf.eprintf "FAIL target: %s\n%!" e;
      exit 1
  | Ok t ->
      check "shiny" (t.egg.shiny <> Frlg_rng.Pokemon_generation.Normal);
      check "held in range"
        (t.egg.held.advance >= 600 && t.egg.held.advance <= 4000);
      check "pickup in range"
        (t.egg.pickup.advance >= 2000 && t.egg.pickup.advance <= 6000);
      check "held wait covers the load"
        (t.held_timings.ingame_delay_ms
       >= Frlg_rng.Rng_timings.egg_held_fixed_duration_ms);
      check "pickup wait covers the talk"
        (t.pickup_timings.ingame_delay_ms
       >= Frlg_rng.Rng_timings.egg_pickup_fixed_duration_ms);
      let again = Result.get_ok (Egg_rng_plan.target plan) in
      check "deterministic" (again.egg = t.egg)

let timings : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 30000;
    csf_delay_ms = 3333;
    recap_delay_ms = 1450;
    teachy_delay_ms = 0;
    ingame_delay_ms = 20000;
  }

let test_presses () =
  (match Egg_presses.held_presses ~step:Wire.Left timings with
  | [ Wire.Wait { wait_ms = 16000 }; Wire.Press { buttons = [ Wire.Left ]; _ } ]
    ->
      ()
  | _ -> check "held presses" false);
  let pickup = Egg_presses.pickup_presses timings in
  check "pickup: start, wait, B, five lines, YES" (List.length pickup = 9);
  match pickup with
  | Wire.Press { buttons = [ Wire.Start ]; _ }
    :: Wire.Wait { wait_ms = 8000 }
    :: _ ->
      ()
  | _ -> check "pickup lead" false

let fake ?(egg = true) ~hatches ~shiny_on calls =
  let attempt = ref 0 in
  ({
     prepare = (fun () -> true);
     make_held = (fun () -> calls := "held" :: !calls);
     collect_egg =
       (fun () ->
         incr attempt;
         calls := "collect" :: !calls);
     hatch = (fun () -> hatches);
     has_egg = (fun () -> egg);
     hatch_on_lap =
       (fun steps ->
         calls := Printf.sprintf "lap %d" steps :: !calls;
         hatches);
     shiny_at =
       (fun slot ->
         calls := Printf.sprintf "summary %d" slot :: !calls;
         !attempt = shiny_on);
     log = ignore;
   }
    : Egg_rng.game_steps)

let plan phase attempts =
  { (Result.get_ok (decode {|{"phase": "held"}|})) with phase; attempts }

let test_run () =
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:0 (ref [])) (plan Prep 1) ~party:2
  in
  check "prepared" (r.end_ = Egg_rng.Prepared);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:0 calls) (plan Held 5) ~party:2
  in
  check "held made" (r.end_ = Egg_rng.Held_made && !calls = [ "held" ]);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:2 calls) (plan Pickup 5) ~party:2
  in
  check "shiny on 2" (r.end_ = Egg_rng.Shiny && r.attempts = 2);
  check "slot 3"
    (List.rev !calls = [ "collect"; "summary 3"; "collect"; "summary 3" ]);
  let r =
    Egg_rng.run
      (fake ~hatches:true ~shiny_on:0 (ref []))
      (plan Pickup 3) ~party:2
  in
  check "not shiny" (r.end_ = Egg_rng.Not_shiny && r.attempts = 3);
  let r =
    Egg_rng.run
      (fake ~hatches:false ~shiny_on:1 (ref []))
      (plan Pickup 3) ~party:2
  in
  check "no hatch" (r.end_ = Egg_rng.No_hatch && r.attempts = 1);
  let r =
    Egg_rng.run
      (fake ~hatches:true ~shiny_on:1 (ref []))
      (plan Pickup 3) ~party:6
  in
  check "party full" (r.end_ = Egg_rng.Party_full);
  let hatch = { (plan Egg_rng_plan.Hatch 1) with hatch_steps = 7000 } in
  let calls = ref [] in
  let r = Egg_rng.run (fake ~hatches:true ~shiny_on:0 calls) hatch ~party:2 in
  check "hatched" (r.end_ = Egg_rng.Hatched && !calls = [ "lap 7000" ]);
  let r =
    Egg_rng.run (fake ~hatches:false ~shiny_on:0 (ref [])) hatch ~party:2
  in
  check "no hatch on the lap" (r.end_ = Egg_rng.No_hatch);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~egg:false ~hatches:true ~shiny_on:0 calls) hatch ~party:2
  in
  check "no egg, no ride" (r.end_ = Egg_rng.No_egg && !calls = [])

(* The hatch ride: east 2 from the man, then whole laps, ending back at the
   lap's start. *)
let test_hatch_legs () =
  let legs = Egg_hatch_ride.legs ~max_steps:7000 in
  let steps =
    List.fold_left (fun n (l : Daycare_step_route.leg) -> n + l.tiles) 0 legs
  in
  check "hatch steps" (steps = 2 + (60 * 117));
  check "back at the lap's start"
    (Daycare_step_route.ends_at (16, 14) legs = (18, 14));
  check "every leg to a wall"
    (List.for_all (fun (l : Daycare_step_route.leg) -> l.to_wall) legs)

let () =
  test_decode ();
  test_target ();
  test_presses ();
  test_run ();
  test_hatch_legs ();
  print_endline "test_egg_rng: ok"

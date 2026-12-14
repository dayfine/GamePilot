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

let rec test_target () =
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
      check "deterministic" (again.egg = t.egg);
      test_side_timings plan t

(* The plan's own calibrations give the target's waits back; a later seed
   offset moves only the title screen's wait. *)
and test_side_timings plan (t : Egg_rng_plan.target) =
  let module EH = Frlg_rng.Egg_calibration_histories in
  let _, own = Result.get_ok (Egg_rng_plan.side_model plan EH.Held) in
  check "own calibrations, own waits"
    (Egg_rng_plan.timings plan t EH.Held own = Ok t.held_timings);
  (match Egg_rng_plan.timings plan t EH.Held { own with seed_offset = 3. } with
  | Ok later ->
      check "seed offset: title wait only"
        (later.seed_delay_ms > t.held_timings.seed_delay_ms
        && later.ingame_delay_ms = t.held_timings.ingame_delay_ms)
  | Error e -> check ("seed offset timings: " ^ e) false);
  match Egg_rng_plan.seed_window plan ~seed:t.egg.held.seed ~radius:5 with
  | Ok (values, position) ->
      check "window holds the seed at its position"
        (List.nth values position = t.egg.held.seed && List.length values <= 11)
  | Error e -> check ("seed window: " ^ e) false

let timings : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 30000;
    csf_delay_ms = 3333;
    recap_delay_ms = 1450;
    teachy_delay_ms = 0;
    ingame_delay_ms = 20000;
  }

let test_presses () =
  (match Egg_presses.held_presses timings with
  | [ Wire.Wait { wait_ms = 16000 }; Wire.Press { buttons = [ Wire.Down ]; _ } ]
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

(* [seeds] says, attempt by attempt, what the pickup's seed ID gives (the
   target 0xBEF4 when the list runs out). *)
let pickup_seed = 0xBEF4

let fake ?(egg = true) ?(seeds = []) ~hatches ~shiny_on calls =
  let attempt = ref 0 in
  ({
     prepare = (fun () -> true);
     held =
       (fun ~party:_ ->
         calls := "held" :: !calls;
         Error "held-frame check not ported yet");
     collect_egg =
       (fun () ->
         incr attempt;
         calls := "collect" :: !calls);
     pickup_seed =
       (fun ~party ->
         calls := Printf.sprintf "pond %d" party :: !calls;
         Option.value
           (List.nth_opt seeds (!attempt - 1))
           ~default:(Ok (Egg_seed_id.Seed { seed = pickup_seed; hits = [] })));
     pickup_target_seed = pickup_seed;
     return_to_man = (fun () -> calls := "man" :: !calls);
     egg_slot = (fun () -> if egg then Some 3 else None);
     hatch_on_lap =
       (fun steps ->
         calls := Printf.sprintf "lap %d" steps :: !calls;
         hatches);
     check_hatched =
       (fun ~timed slot ->
         calls :=
           Printf.sprintf "summary %d%s" slot (if timed then "" else " untimed")
           :: !calls;
         !attempt = shiny_on);
     log = ignore;
   }
    : Egg_rng.game_steps)

let plan phase attempts =
  {
    (Result.get_ok (decode {|{"phase": "held"}|})) with
    phase;
    attempts;
    hatch_steps = 6000;
  }

let test_run () =
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:0 (ref [])) (plan Prep 1) ~party:2
  in
  check "prepared" (r.end_ = Egg_rng.Prepared);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:0 calls) (plan Held 5) ~party:2
  in
  check "held stub fails" (r.end_ = Egg_rng.Held_failed && !calls = [ "held" ]);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:2 calls) (plan Pickup 5) ~party:2
  in
  check "shiny on 2" (r.end_ = Egg_rng.Shiny && r.attempts = 2);
  check "egg's slot 3, hatched on the lap"
    (List.rev !calls
    = [
        "collect";
        "pond 2";
        "man";
        "lap 6000";
        "summary 3";
        "collect";
        "pond 2";
        "man";
        "lap 6000";
        "summary 3";
      ]);
  let calls = ref [] in
  let r =
    Egg_rng.run
      (fake ~egg:false ~hatches:true ~shiny_on:1 calls)
      (plan Pickup 3) ~party:2
  in
  check "no egg after the YES: stop at once, no ride"
    (r.end_ = Egg_rng.No_egg && r.attempts = 1
    && List.rev !calls = [ "collect"; "pond 2"; "man" ]);
  let calls = ref [] in
  let seeds =
    [
      Ok (Egg_seed_id.Seed { seed = 0x1234; hits = [] });
      Ok (Egg_seed_id.Retry "x");
    ]
  in
  let r =
    Egg_rng.run
      (fake ~seeds ~hatches:true ~shiny_on:3 calls)
      (plan Pickup 5) ~party:2
  in
  check "wrong seed and failed catch reset, the third hatches"
    (r.end_ = Egg_rng.Shiny && r.attempts = 3
    && List.length (List.filter (( = ) "man") !calls) = 1);
  let seeds = List.init 5 (fun _ -> Ok Egg_seed_id.No_match) in
  let r =
    Egg_rng.run
      (fake ~seeds ~hatches:true ~shiny_on:9 (ref []))
      (plan Pickup 9) ~party:2
  in
  check "five empty searches stop"
    (r.end_ = Egg_rng.Seed_id_failed && r.attempts = 5);
  let seeds = [ Ok Egg_seed_id.Shiny ] in
  let r =
    Egg_rng.run
      (fake ~seeds ~hatches:true ~shiny_on:9 (ref []))
      (plan Pickup 9) ~party:2
  in
  check "a pond shiny stops" (r.end_ = Egg_rng.Pond_shiny);
  let r =
    Egg_rng.run
      (fake ~seeds:[ Error "no battle" ] ~hatches:true ~shiny_on:9 (ref []))
      (plan Pickup 9) ~party:2
  in
  check "a seed-ID error stops" (r.end_ = Egg_rng.Seed_id_failed);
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
  (match
     decode
       {|{"phase": "pickup", "held_ingame_offset": -40, "pickup_boot_offset_ms": 17}|}
   with
  | Ok p ->
      check "side offsets"
        (p.held_offsets = { boot_offset_ms = 0; ingame_offset = -40 }
        && p.pickup_offsets = { boot_offset_ms = 17; ingame_offset = 0 })
  | Error _ -> check "side offsets decode" false);
  let r =
    Egg_rng.run
      (fake ~hatches:true ~shiny_on:1 (ref []))
      (plan Pickup 3) ~party:5
  in
  check "no room for the egg and the catch" (r.end_ = Egg_rng.Party_full);
  let hatch = { (plan Egg_rng_plan.Hatch 1) with hatch_steps = 7000 } in
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny_on:(-1) calls) hatch ~party:2
  in
  check "hatched, read untimed"
    (r.end_ = Egg_rng.Hatched
    && List.rev !calls = [ "lap 7000"; "summary 3 untimed" ]);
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

(* The miss search's windows: the target seed first, then its table
   neighbours (3 rows each side, cut at the table's start). *)
let test_miss_windows () =
  let seeds = [| 0x10; 0x20; 0x30; 0x40; 0x50; 0x60; 0x70 |] in
  let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any in
  let target : Frlg_rng.Egg_target.t =
    { held = st 0x20 300; pickup = st 0x99 1000; pid = 0; shiny = Star }
  in
  let held, pickup = Egg_miss_report.windows ~seeds target in
  check "held seeds"
    (held.seeds = [ 0x20; 0x10; 0x30; 0x40; 0x50 ]
    && held.target_advance = 300 && held.radius = 64);
  check "pickup seed not in the table: alone"
    (pickup.seeds = [ 0x99 ] && pickup.radius = 128)

(* The hatched Squirtle of 2026-12-13-00k-egg-hatch-testing-1 (h06, h07). *)
let test_describe () =
  let obs : Frlg_rng.Rng_miss_search.observation =
    {
      nature = Some 8;
      gender = Male;
      level = 5;
      stats = Some { hp = 20; atk = 11; def = 13; spa = 9; spd = 12; spe = 10 };
    }
  in
  let squirtle : Frlg_rng.Base_stats.entry =
    {
      base = { hp = 44; atk = 48; def = 65; spa = 50; spd = 64; spe = 43 };
      gender_threshold = 30;
    }
  in
  let line = Egg_miss_report.describe (Some squirtle) ~species:"squirtle" obs in
  let ranges =
    "IVs HP 12-31, Atk 24-31, Def 10-29, SpA 0-31, SpD 12-31, Spe 14-31"
  in
  check ("describe: " ^ line)
    (String.length line > String.length ranges
    && String.sub line
         (String.length line - String.length ranges)
         (String.length ranges)
       = ranges);
  check "no base stats: the reading alone"
    (not
       (String.contains
          (Egg_miss_report.describe None ~species:"squirtle" obs)
          ';'))

let () =
  test_miss_windows ();
  test_describe ();
  test_decode ();
  test_target ();
  test_presses ();
  test_run ();
  test_hatch_legs ();
  print_endline "test_egg_rng: ok"

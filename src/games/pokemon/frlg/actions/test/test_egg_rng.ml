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

let decode ?options json =
  Egg_rng_plan.decode ?options ~fallback ~default_frame_model:"switch"
    (obj json)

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

(* The console's save held A91A advance 594 (Egg_miss_search's console test):
   pinned there with the calibrated pickup seed 9177, the soonest shiny pickup
   for its PID low half BF4E is advance 16916. *)
let test_pinned_target () =
  let plan =
    decode
      ~options:(Run_options.set Run_options.none "aim" "single")
      {|{"phase": "pickup", "tid": 15287, "sid": 51290, "held_seed": "A91A",
         "held_advances": [594, 594], "pickup_seed": "9177",
         "pickup_advances": [2000, 20000]}|}
  in
  (match Result.map Egg_rng_plan.target plan with
  | Ok (Ok t) ->
      check
        ("pinned target: " ^ Frlg_rng.Egg_target.describe t.egg)
        (Frlg_rng.Egg_target.describe t.egg
        = "held A91A advance 594, pickup 9177 advance 16916: PID 4CA5BF4E, star"
        )
  | Ok (Error e) -> check ("pinned target: " ^ e) false
  | Error _ -> check "pinned plan decodes" false);
  check "a seed that is not hex"
    (Result.is_error (decode {|{"phase": "pickup", "held_seed": "XYZ"}|}));
  check "a seed past 16 bits"
    (Result.is_error (decode {|{"phase": "pickup", "pickup_seed": "1FFFF"}|}));
  match decode {|{"phase": "pickup", "held_seed": "0001"}|} with
  | Ok p ->
      check "a seed not in the table" (Result.is_error (Egg_rng_plan.target p))
  | Error _ -> check "a hex seed decodes" false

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

(* [pickup]: what the pickup phase returns. *)
let fake ?(egg = true) ?(pickup = Ok (Egg_pickup_phase.Hatched_shiny, 2))
    ~hatches ~shiny calls =
  ({
     prepare = (fun () -> true);
     held =
       (fun ~party:_ ->
         calls := "held" :: !calls;
         Error "held-frame check not ported yet");
     pickup =
       (fun ~party ->
         calls := Printf.sprintf "pickup %d" party :: !calls;
         pickup);
     egg_slot = (fun () -> if egg then Some 3 else None);
     hatch_on_lap =
       (fun steps ->
         calls := Printf.sprintf "lap %d" steps :: !calls;
         hatches);
     check_hatched =
       (fun slot ->
         calls := Printf.sprintf "summary %d" slot :: !calls;
         shiny);
     log = ignore;
   }
    : Egg_rng.game_steps)

let plan phase attempts =
  {
    (Result.get_ok (decode {|{"phase": "held"}|})) with
    phase;
    attempts;
    hatch_steps = 6000;
    rare_candies = 5;
  }

let pickup_ends () =
  let off = { Frlg_rng.Rng_calibration_history.seed = 0x2EC0; advance = 599 } in
  let ends =
    Egg_pickup_phase.
      [
        (Hatched_shiny, Egg_rng.Shiny);
        (Hit_not_shiny, Egg_rng.Target_not_shiny);
        (Out_of_attempts, Egg_rng.Not_shiny);
        (Shiny_at_pond, Egg_rng.Pond_shiny);
        (Egg_missing, Egg_rng.No_egg);
        (Not_hatched, Egg_rng.No_hatch);
        (Held_missed off, Egg_rng.Held_missed off);
      ]
  in
  List.iter
    (fun (e, want) ->
      let r =
        Egg_rng.run
          (fake ~pickup:(Ok (e, 4)) ~hatches:true ~shiny:false (ref []))
          (plan Pickup 5) ~party:2
      in
      check "pickup end mapped" (r.end_ = want && r.attempts = 4))
    ends;
  let r =
    Egg_rng.run
      (fake ~pickup:(Error "no battle") ~hatches:true ~shiny:false (ref []))
      (plan Pickup 5) ~party:2
  in
  check "a pickup error stops" (r.end_ = Egg_rng.Pickup_failed)

let test_run () =
  let r =
    Egg_rng.run
      (fake ~hatches:true ~shiny:false (ref []))
      (plan Prep 1) ~party:2
  in
  check "prepared" (r.end_ = Egg_rng.Prepared);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny:false calls) (plan Held 5) ~party:2
  in
  check "held stub fails" (r.end_ = Egg_rng.Held_failed && !calls = [ "held" ]);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny:false calls) (plan Pickup 5) ~party:2
  in
  check "pickup phase: shiny on 2"
    (r.end_ = Egg_rng.Shiny && r.attempts = 2 && !calls = [ "pickup 2" ]);
  pickup_ends ();
  (match
     decode
       {|{"phase": "pickup", "held_ingame_offset": -40, "pickup_boot_offset_ms": 17}|}
   with
  | Ok p ->
      check "side offsets"
        (p.held_offsets = { boot_offset_ms = 0; ingame_offset = -40 }
        && p.pickup_offsets = { boot_offset_ms = 17; ingame_offset = 0 })
  | Error _ -> check "side offsets decode" false);
  let calls = ref [] in
  let r =
    Egg_rng.run (fake ~hatches:true ~shiny:true calls) (plan Pickup 3) ~party:5
  in
  check "no room for the egg and the catch"
    (r.end_ = Egg_rng.Party_full && !calls = []);
  let hatch = { (plan Egg_rng_plan.Hatch 1) with hatch_steps = 7000 } in
  let calls = ref [] in
  let r = Egg_rng.run (fake ~hatches:true ~shiny:false calls) hatch ~party:2 in
  check "hatched, read"
    (r.end_ = Egg_rng.Hatched && List.rev !calls = [ "lap 7000"; "summary 3" ]);
  let r =
    Egg_rng.run (fake ~hatches:false ~shiny:false (ref [])) hatch ~party:2
  in
  check "no hatch on the lap" (r.end_ = Egg_rng.No_hatch);
  let calls = ref [] in
  let r =
    Egg_rng.run
      (fake ~egg:false ~hatches:true ~shiny:false calls)
      hatch ~party:2
  in
  check "no egg, no ride" (r.end_ = Egg_rng.No_egg && !calls = [])

(* The hatch ride: south and east from the man to row 16's east wall, then
   whole laps along row 16, ending back at the lap's start. *)
let test_hatch_legs () =
  let legs = Egg_hatch_ride.legs ~max_steps:7000 in
  let steps =
    List.fold_left (fun n (l : Daycare_step_route.leg) -> n + l.tiles) 0 legs
  in
  check "hatch steps" (steps = 14 + (38 * 184));
  check "back at the lap's start"
    (Daycare_step_route.ends_at (16, 14) legs = (28, 16));
  check "lap's far end"
    (Daycare_step_route.ends_at (28, 16) [ List.hd Egg_hatch_ride.lap ]
    = (9, 16));
  let ends =
    List.fold_left
      (fun ends l -> Daycare_step_route.ends_at (List.hd ends) [ l ] :: ends)
      [ (16, 14) ]
      legs
  in
  check "off row 14 after the first leg"
    (List.for_all (fun (_, y) -> y <> 14) (List.tl (List.rev ends) |> List.tl));
  check "every leg to a wall"
    (List.for_all (fun (l : Daycare_step_route.leg) -> l.to_wall) legs)

(* The miss search's windows: the target seed first, then its table
   neighbours (3 rows each side, cut at the table's start). *)
let test_miss_windows () =
  let seeds = [| 0x10; 0x20; 0x30; 0x40; 0x50; 0x60; 0x70 |] in
  let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any in
  let target : Frlg_rng.Egg_target.t =
    {
      held = st 0x20 300;
      pickup = st 0x99 1000;
      pid = 0;
      shiny = Star;
      shiny_advances = [ 1000 ];
    }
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
  test_pinned_target ();
  test_presses ();
  test_run ();
  test_hatch_legs ();
  print_endline "test_egg_rng: ok"

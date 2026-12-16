(* Unit tests for Rolling_calibrator: a jitter spike ignored, the 10-sample
   window beside the run's scores, advance convergence, no outlier rejection,
   and parity-lock detection.
   Fakes: pure 2-advance/frame Switch and 1-advance/frame mGBA timing models
   standing in for live hardware RNG advances, plus a small inline subset of
   Switch seed-table rows for the five Console B target scenarios. *)

open Frlg_rng

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let expect_accepted name = function
  | Rolling_calibrator.Updated { state; estimate; _ } -> (state, estimate)
  | Nothing_matched | Tied _ ->
      Printf.eprintf "FAIL %s: no estimate\n%!" name;
      exit 1

(* One miss with one matched state. *)
let record1 cal ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset
    ~seed_delta_frames ~advance_delta =
  Rolling_calibrator.record cal ~used_boot_offset_ms ~used_ingame_offset
    ~used_csf_offset
    ~hits:[ (seed_delta_frames, advance_delta) ]

let test_jitter_spike_ignored () =
  (* 3 steady samples at boot_offset_ms = -100 (seed_delta_frames = 0),
     followed by a single +2 frame cold-boot jitter spike (~33.33 ms): the
     repeats score once, the tie goes to the start (the prior), so the offset
     stays. *)
  let feed cal ~boot ~seed_delta =
    record1 cal ~used_boot_offset_ms:boot ~used_ingame_offset:0
      ~used_csf_offset:0.0 ~seed_delta_frames:seed_delta ~advance_delta:0
    |> expect_accepted "steady/jitter"
  in
  let cal = Rolling_calibrator.empty in
  let cal, e1 = feed cal ~boot:(-100) ~seed_delta:0 in
  let cal, e2 = feed cal ~boot:e1.boot_offset_ms ~seed_delta:0 in
  let cal, e3 = feed cal ~boot:e2.boot_offset_ms ~seed_delta:0 in
  check_eq ~show:string_of_int "steady boot after 3 samples" (-100)
    e3.boot_offset_ms;
  check_eq ~show:string_of_int "steady count" 3 e3.sample_count;
  let _cal, e4 = feed cal ~boot:e3.boot_offset_ms ~seed_delta:2 in
  check_eq ~show:string_of_int "count after spike" 4 e4.sample_count;
  check_eq ~show:string_of_int "boot kept" (-100) e4.boot_offset_ms

let test_window_cap_at_10 () =
  (* 10 samples implying boot = -100, then samples implying boot = 0 (6
     frames later): the window stays capped at 10, and the scores hold only
     the window's misses (the same miss at the same aim counted once). *)
  let feed_n cal n ~boot ~seed_delta =
    let rec loop c last k =
      if k = 0 then (c, last)
      else
        let c', est =
          record1 c ~used_boot_offset_ms:boot ~used_ingame_offset:0
            ~used_csf_offset:0.0 ~seed_delta_frames:seed_delta ~advance_delta:0
          |> expect_accepted "window"
        in
        loop c' est (k - 1)
    in
    loop cal
      {
        boot_offset_ms = 0;
        ingame_offset = 0;
        csf_offset = 0.0;
        sample_count = 0;
      }
      n
  in
  let cal, est10 =
    feed_n Rolling_calibrator.empty 10 ~boot:(-100) ~seed_delta:0
  in
  check_eq ~show:string_of_int "capped at 10 after 10 samples" 10
    (Rolling_calibrator.count cal);
  check_eq ~show:string_of_int "offset at 10 samples" (-100)
    est10.boot_offset_ms;
  (* An 11th sample at boot = 0 leaves the window at 10, the offset kept. *)
  let cal, est11 = feed_n cal 1 ~boot:0 ~seed_delta:0 in
  check_eq ~show:string_of_int "still capped at 10 on 11th" 10
    est11.sample_count;
  check_eq ~show:string_of_int "one later miss does not move it" (-100)
    est11.boot_offset_ms;
  (* 9 more at boot = 0 push the -100 misses out of the window, and out of
     the scores with them: the offset moves to 0. *)
  let cal, est20 = feed_n cal 9 ~boot:0 ~seed_delta:0 in
  check_eq ~show:string_of_int "still capped at 10 on 20th" 10
    (Rolling_calibrator.count cal);
  check_eq ~show:string_of_int "the window's misses move it" 0
    est20.boot_offset_ms;
  check_eq ~show:string_of_int "only the window's misses scored" 1
    (List.length (Rng_offset_scores.misses (Rolling_calibrator.scores cal)))

let test_advance_convergence () =
  (* True ideal ingame_offset is -7 (odd). Start at 0 and simulate noisy
     observations with ±1 advance jitter around true -7:
       observed advance_delta = used_ingame_offset - (-7) + jitter.
     Verify the scores' best converges cleanly to -7. *)
  let true_ideal = -7 in
  let jitters = [ 0; 1; -1; 0; 1; -1; 0; 0 ] in
  let cal, est =
    List.fold_left
      (fun (c, (prev : Rolling_calibrator.estimate)) jitter ->
        let used = prev.ingame_offset in
        let advance_delta = used - true_ideal + jitter in
        record1 c ~used_boot_offset_ms:0 ~used_ingame_offset:used
          ~used_csf_offset:0.0 ~seed_delta_frames:0 ~advance_delta
        |> expect_accepted "advance")
      ( Rolling_calibrator.empty,
        {
          boot_offset_ms = 0;
          ingame_offset = 0;
          csf_offset = 0.0;
          sample_count = 0;
        } )
      jitters
  in
  check_eq ~show:string_of_int "sample count" (List.length jitters)
    (Rolling_calibrator.count cal);
  check_eq ~show:string_of_int "converged to -7" true_ideal est.ingame_offset

let test_no_outlier_rejection () =
  (* A miss 31 frames and 51 advances off joins the scores (the fork's
     outlier bounds); one agreeing pair outweighs it. *)
  let feed cal ~sd ~ad =
    record1 cal ~used_boot_offset_ms:(-50) ~used_ingame_offset:4
      ~used_csf_offset:0.0 ~seed_delta_frames:sd ~advance_delta:ad
    |> expect_accepted "no outlier"
  in
  let cal, _ = feed Rolling_calibrator.empty ~sd:0 ~ad:0 in
  let cal, far = feed cal ~sd:31 ~ad:51 in
  check_eq ~show:string_of_int "a far miss counts" 2 far.sample_count;
  check_eq ~show:string_of_int "a lone far miss vs a lone near one" 4
    far.ingame_offset;
  let _, est = feed cal ~sd:0 ~ad:0 in
  check_eq ~show:string_of_int "agreeing misses keep the boot" (-50)
    est.boot_offset_ms;
  (* A fresh run's first miss sets the offset, however far it is. *)
  let _, first =
    record1 Rolling_calibrator.empty ~used_boot_offset_ms:0
      ~used_ingame_offset:0 ~used_csf_offset:0.0 ~seed_delta_frames:0
      ~advance_delta:108
    |> expect_accepted "a first miss of +108 advances"
  in
  check_eq ~show:string_of_int "first miss moves the in-game offset" (-108)
    first.ingame_offset

let encounter_slots_path = "../../assets/encounter_slots_firered.json"
let console_b_tid_xor_sid = 15287 lxor 51290
let min_adv = 900
let max_adv = 4000

(* Subset of the Switch FireRed English "Mono / Help / A" seed column covering
   the five Console B target scenarios (plus 0x7364, the next Electabuzz target
   after skipping parity-locked 0x4ADF/1732). *)
let load_switch_column () =
  let delays = [| 30537; 31402; 31703; 35187; 37854; 40539 |] in
  let seeds = [| 0x1E1B; 0xA533; 0xB574; 0x4ADF; 0x1E44; 0x7364 |] in
  (delays, seeds)

let load_slots ~kind ~location =
  match
    Encounters_database.of_json (Yojson.Safe.from_file encounter_slots_path)
  with
  | Error e -> failwith e
  | Ok db -> (
      match Encounters_database.slots db ~kind ~location with
      | Some s -> s
      | None -> failwith ("missing slots for " ^ kind ^ "/" ^ location))

(* Switch 2-adv/frame hardware model calibrated from Console B live runs:
   csf_offset adds 0 advances on Switch, and each overworld frame advances the
   RNG by 2 from a fixed per-location hardware baseline [hw_base]. *)
let switch_hardware_advance ~hw_base (timings : Rng_timings.t) =
  let dur = Rng_timings.switch.frame_duration_ms in
  let frames =
    int_of_float (Float.round (float_of_int timings.ingame_delay_ms /. dur))
  in
  hw_base + (2 * frames)

let switch_calibrations ingame_offset =
  let csf_offset = ingame_offset land 1 in
  {
    Rng_timings.no_calibrations with
    csf_offset = float_of_int csf_offset;
    ingame_offset = float_of_int (ingame_offset - csf_offset);
  }

let simulate_switch_hunt ~delays ~seeds ~kind ~location ~species ~expected_seed
    ~expected_adv ~hw_base ~start_offset ~max_attempts =
  let slots = load_slots ~kind ~location in
  let find_target ~exclude_targets ingame_offset =
    let calibrations = switch_calibrations ingame_offset in
    Wild_target.find ~calibrations ~exclude_targets Rng_timings.switch ~delays
      ~seeds slots ~species ~tid_xor_sid:console_b_tid_xor_sid
      ~min_advance:min_adv ~max_advance:max_adv
    |> Option.get
  in
  let first = find_target ~exclude_targets:[] start_offset in
  check_eq ~show:(Printf.sprintf "0x%04X")
    (species ^ " initial seed")
    expected_seed first.seed;
  check_eq ~show:string_of_int
    (species ^ " initial advance")
    expected_adv first.advance;
  let rec loop attempt cal excluded ingame_offset =
    if attempt > max_attempts then Error "did not converge within max_attempts"
    else
      let tgt = find_target ~exclude_targets:excluded ingame_offset in
      let landed = switch_hardware_advance ~hw_base tgt.timings in
      let delta = landed - tgt.advance in
      if delta = 0 then Ok (attempt, List.length excluded, tgt.seed, tgt.advance)
      else
        let cal', est =
          record1 cal ~used_boot_offset_ms:0 ~used_ingame_offset:ingame_offset
            ~used_csf_offset:0.0 ~seed_delta_frames:0 ~advance_delta:delta
          |> expect_accepted species
        in
        if Rolling_calibrator.parity_locked cal' then
          loop (attempt + 1)
            (Rolling_calibrator.reset cal')
            ((tgt.seed, tgt.advance) :: excluded)
            est.ingame_offset
        else loop (attempt + 1) cal' excluded est.ingame_offset
  in
  loop 1 Rolling_calibrator.empty [] start_offset

let test_console_b_five_targets () =
  let delays, seeds = load_switch_column () in
  let cases =
    [
      ("oddish", "grass", "route_7", 0xA533, 1635, 577, false);
      ("growlithe", "grass", "route_7", 0x1E44, 1705, 577, false);
      ("psyduck", "surfing", "viridian_city", 0x1E1B, 1652, 576, false);
      ("ekans", "grass", "route_10", 0xB574, 2013, 577, false);
      ("electabuzz", "grass", "power_plant", 0x4ADF, 1732, 577, true);
    ]
  in
  List.iter
    (fun ( species,
           kind,
           location,
           expected_seed,
           expected_adv,
           hw_base,
           expect_switch ) ->
      match
        simulate_switch_hunt ~delays ~seeds ~kind ~location ~species
          ~expected_seed ~expected_adv ~hw_base ~start_offset:(-25)
          ~max_attempts:20
      with
      | Ok (attempts, skipped, seed, adv) ->
          Printf.printf
            "  %-10s converged in %d attempt(s) (skipped=%d) on %04X/%d\n%!"
            species attempts skipped seed adv;
          if expect_switch then (
            check_eq ~show:string_of_bool
              (species ^ " skipped parity-locked target")
              true (skipped >= 1);
            check_eq ~show:string_of_bool
              (species ^ " switched off 4ADF/1732")
              true
              (seed <> expected_seed || adv <> expected_adv))
          else (
            check_eq ~show:string_of_int
              (species ^ " skipped 0 targets")
              0 skipped;
            check_eq ~show:(Printf.sprintf "0x%04X")
              (species ^ " stayed on seed")
              expected_seed seed;
            check_eq ~show:string_of_int
              (species ^ " stayed on advance")
              expected_adv adv)
      | Error msg ->
          Printf.eprintf "FAIL %s (%04X/%d): %s\n%!" species expected_seed
            expected_adv msg;
          exit 1)
    cases

let test_parity_lock_unit () =
  let feed cal ~used ~delta =
    record1 cal ~used_boot_offset_ms:0 ~used_ingame_offset:used
      ~used_csf_offset:0.0 ~seed_delta_frames:0 ~advance_delta:delta
    |> expect_accepted "parity_unit"
    |> fst
  in
  (* 2 bracketing samples are not yet enough (< 3). *)
  let c1 = feed Rolling_calibrator.empty ~used:(-25) ~delta:(-1) in
  let c2 = feed c1 ~used:(-24) ~delta:1 in
  check_eq ~show:string_of_bool "2 samples not parity locked" false
    (Rolling_calibrator.parity_locked c2);
  (* 3rd sample completing -1/+1/-1 bracket triggers parity lock. *)
  let c3 = feed c2 ~used:(-25) ~delta:(-1) in
  check_eq ~show:string_of_bool "3 bracketing samples trigger parity lock" true
    (Rolling_calibrator.parity_locked c3);
  (* Reset clears parity lock and sample count. *)
  let reset_c = Rolling_calibrator.reset c3 in
  check_eq ~show:string_of_bool "reset clears parity lock" false
    (Rolling_calibrator.parity_locked reset_c);
  check_eq ~show:string_of_int "reset clears count" 0
    (Rolling_calibrator.count reset_c);
  (* Same-side misses (-1, -1, -1) do not trigger parity lock. *)
  let same_side =
    Rolling_calibrator.empty
    |> feed ~used:(-25) ~delta:(-1)
    |> feed ~used:(-25) ~delta:(-1)
    |> feed ~used:(-25) ~delta:(-1)
  in
  check_eq ~show:string_of_bool "same-side -1 misses not parity locked" false
    (Rolling_calibrator.parity_locked same_side);
  (* Having ever hit advance_delta = 0 on the target seed in the window
     prevents parity lock. *)
  let hit_zero =
    Rolling_calibrator.empty |> feed ~used:(-24) ~delta:0
    |> feed ~used:(-25) ~delta:(-1)
    |> feed ~used:(-24) ~delta:1
    |> feed ~used:(-25) ~delta:(-1)
  in
  check_eq ~show:string_of_bool "prior exact hit prevents parity lock" false
    (Rolling_calibrator.parity_locked hit_zero);
  (* Console B Static Electrode 5217/1015: same-offset parity straddling at
     used_ingame_offset = 3 (+1, -1, +1) triggers parity lock, and a prior
     off-seed advance_delta = 0 hit (e.g. 7D40 hitting 1015 (+0)) does not
     clear parity lock on the target seed. *)
  let feed_seed cal ~used ~seed_delta ~delta =
    record1 cal ~used_boot_offset_ms:0 ~used_ingame_offset:used
      ~used_csf_offset:0.0 ~seed_delta_frames:seed_delta ~advance_delta:delta
    |> expect_accepted "parity_same_offset"
    |> fst
  in
  let same_offset_straddle =
    Rolling_calibrator.empty
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:1
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:(-1)
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:1
  in
  check_eq ~show:string_of_bool "same-offset +1/-1/+1 triggers parity lock" true
    (Rolling_calibrator.parity_locked same_offset_straddle);
  let off_seed_zero_then_straddle =
    Rolling_calibrator.empty
    |> feed_seed ~used:3 ~seed_delta:1 ~delta:0
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:1
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:(-1)
    |> feed_seed ~used:3 ~seed_delta:0 ~delta:1
  in
  check_eq ~show:string_of_bool
    "off-seed 0 hit does not prevent parity lock on target seed" true
    (Rolling_calibrator.parity_locked off_seed_zero_then_straddle)

(* Observed Console B Static Electrode #1 successful 2-attempt Luxury Ball catch
   on EVEN target A91A/1040 (paired positive trace alongside the failed ODD
   5217/1015 parity-locked trace above):
   - Attempt 1 (boot=747, ingame=4): hit 5FD4 (-1 frame), advance 1042 (+2 adv)
     -> calibrates to boot_offset_ms=764, ingame_offset=2; not parity locked.
   - Attempt 2 (boot=764, ingame=2): lands exact A91A/1040 (0 frames, 0 adv)
     -> converges cleanly at boot_offset_ms=764, ingame_offset=2; parity_locked
        remains false. *)
let test_console_b_electrode_success () =
  let cal1, est1 =
    record1 Rolling_calibrator.empty ~used_boot_offset_ms:747
      ~used_ingame_offset:4 ~used_csf_offset:0.0 ~seed_delta_frames:(-1)
      ~advance_delta:2
    |> expect_accepted "electrode A91A/1040 attempt 1"
  in
  check_eq ~show:string_of_int "attempt 1 boot_offset_ms" 764
    est1.boot_offset_ms;
  check_eq ~show:string_of_int "attempt 1 ingame_offset" 2 est1.ingame_offset;
  check_eq ~show:string_of_int "attempt 1 sample_count" 1 est1.sample_count;
  check_eq ~show:string_of_bool "attempt 1 not parity locked" false
    (Rolling_calibrator.parity_locked cal1);
  let cal2, est2 =
    record1 cal1 ~used_boot_offset_ms:est1.boot_offset_ms
      ~used_ingame_offset:est1.ingame_offset ~used_csf_offset:0.0
      ~seed_delta_frames:0 ~advance_delta:0
    |> expect_accepted "electrode A91A/1040 attempt 2"
  in
  check_eq ~show:string_of_int "attempt 2 boot_offset_ms" 764
    est2.boot_offset_ms;
  check_eq ~show:string_of_int "attempt 2 ingame_offset" 2 est2.ingame_offset;
  check_eq ~show:string_of_int "attempt 2 sample_count" 2 est2.sample_count;
  check_eq ~show:string_of_bool "attempt 2 not parity locked" false
    (Rolling_calibrator.parity_locked cal2)

(* Slice 2: mGBA (1 advance/frame) never triggers parity-lock target switching
   and converges cleanly on both odd and even advances. *)
let test_mgba_non_regression () =
  let dur = Rng_timings.mgba.frame_duration_ms in
  let mgba_hw_advance ~hw_base (timings : Rng_timings.t) =
    let frames =
      int_of_float (Float.round (float_of_int timings.ingame_delay_ms /. dur))
    in
    hw_base + frames
  in
  let check_target ~label ~target_adv ~hw_base =
    let rec loop attempt cal ingame_offset =
      if attempt > 10 then (
        Printf.eprintf "FAIL mgba %s: did not converge\n%!" label;
        exit 1)
      else
        let cals =
          {
            Rng_timings.no_calibrations with
            ingame_offset = float_of_int ingame_offset;
          }
        in
        let timings =
          Rng_timings.sweet_scent Rng_timings.mgba ~seed_delay_ms:30756
            ~advances:target_adv ~use_teachy_tv:false cals
          |> Result.get_ok
        in
        let landed = mgba_hw_advance ~hw_base timings in
        let delta = landed - target_adv in
        if delta = 0 then attempt
        else
          let cal', est =
            record1 cal ~used_boot_offset_ms:0 ~used_ingame_offset:ingame_offset
              ~used_csf_offset:0.0 ~seed_delta_frames:0 ~advance_delta:delta
            |> expect_accepted label
          in
          check_eq ~show:string_of_bool
            (label ^ " never parity-locks on mGBA")
            false
            (Rolling_calibrator.parity_locked cal');
          loop (attempt + 1) cal' est.ingame_offset
    in
    let attempts = loop 1 Rolling_calibrator.empty 0 in
    Printf.printf "  mgba %-6s (adv=%d) converged in %d attempt(s)\n%!" label
      target_adv attempts
  in
  check_target ~label:"odd" ~target_adv:1555 ~hw_base:390;
  check_target ~label:"even" ~target_adv:1556 ~hw_base:390

(* The fork's CSF bump: a miss by +1 advance bumps it -0.5 frames, by -1 +0.5,
   remainder 2 (keeping its sign); other misses keep it. A hit on
   the advance keeps the in-game offset in use. *)
let test_csf_half_frame_bump () =
  let show = Printf.sprintf "%.1f" in
  let next used d =
    Rolling_calibrator.next_csf ~used_csf_offset:used ~advance_delta:d
  in
  check_eq ~show "+1 from 0" (-0.5) (next 0.0 1);
  check_eq ~show "-1 from 0" 0.5 (next 0.0 (-1));
  check_eq ~show "-1 from 1.5 wraps" 0.0 (next 1.5 (-1));
  check_eq ~show "+1 from -1.5 wraps" 0.0 (next (-1.5) 1);
  check_eq ~show "+2 keeps" 1.0 (next 1.0 2);
  check_eq ~show "0 keeps" 0.5 (next 0.5 0);
  let _, est =
    record1 Rolling_calibrator.empty ~used_boot_offset_ms:0
      ~used_ingame_offset:7 ~used_csf_offset:1.0 ~seed_delta_frames:2
      ~advance_delta:0
    |> expect_accepted "advance hit"
  in
  check_eq ~show:string_of_int "advance hit keeps in-game" 7 est.ingame_offset;
  check_eq ~show "advance hit keeps csf" 1.0 est.csf_offset;
  let _, est =
    record1 Rolling_calibrator.empty ~used_boot_offset_ms:0
      ~used_ingame_offset:22 ~used_csf_offset:0.0 ~seed_delta_frames:0
      ~advance_delta:1
    |> expect_accepted "one past"
  in
  check_eq ~show:string_of_int "one past: in-game moved" 21 est.ingame_offset;
  check_eq ~show "one past: csf -0.5" (-0.5) est.csf_offset

(* The fork's get_advances_radius halves per miss; the scores need the whole
   1024 every miss. *)
let test_advances_radius () =
  check_eq ~show:string_of_int "advances radius" 1024
    Rolling_calibrator.advances_radius

(* One miss of several states, each [(seed_delta_frames, advance_delta)], at
   offsets 0 / 0: a state's implied in-game offset is [-advance_delta]. *)
let record_cloud cal hits =
  Rolling_calibrator.record cal ~used_boot_offset_ms:0 ~used_ingame_offset:0
    ~used_csf_offset:0.0 ~hits

let expect_tied name = function
  | Rolling_calibrator.Tied state -> state
  | Nothing_matched | Updated _ ->
      Printf.eprintf "FAIL %s: expected a tie\n%!" name;
      exit 1

(* The fork's update_history: two ambiguous misses whose clouds meet at two
   offsets by chance (100 and 500) tie, and nothing moves. *)
let test_chance_clouds_tie () =
  let show = string_of_int in
  let cal =
    record_cloud Rolling_calibrator.empty [ (0, -100); (1, -500) ]
    |> expect_tied "first cloud"
  in
  check_eq ~show "first cloud held" 1 (Rolling_calibrator.uncertain_count cal);
  let cal =
    record_cloud cal [ (0, -101); (1, -500); (0, -900) ]
    |> expect_tied "second cloud"
  in
  check_eq ~show "both clouds held" 2 (Rolling_calibrator.uncertain_count cal);
  check_eq ~show "nothing scored" 0
    (List.length (Rng_offset_scores.misses (Rolling_calibrator.scores cal)));
  check_eq ~show "window empty" 0 (Rolling_calibrator.count cal)

(* An offset a third miss repeats wins: every held miss commits its state
   nearest it, and the aim moves there. *)
let test_repeated_offset_moves () =
  let show = string_of_int in
  let cal =
    record_cloud Rolling_calibrator.empty [ (0, -100); (1, -500) ]
    |> expect_tied "first"
  in
  let cal =
    record_cloud cal [ (0, -101); (1, -500); (0, -900) ] |> expect_tied "second"
  in
  match record_cloud cal [ (1, -500); (0, -1300) ] with
  | Rolling_calibrator.Updated { state; estimate; attempts } ->
      check_eq ~show "attempts decided" 3 attempts;
      check_eq ~show "uncertain cleared" 0
        (Rolling_calibrator.uncertain_count state);
      check_eq ~show "window" 3 estimate.sample_count;
      check_eq ~show "in-game moved to the repeat" 500 estimate.ingame_offset;
      check_eq ~show "boot a frame earlier" (-17) estimate.boot_offset_ms
  | Nothing_matched | Tied _ ->
      Printf.eprintf "FAIL repeated offset: not decided\n%!";
      exit 1

(* One in-game offset, whatever the seeds: decided at once, as the fork. *)
let test_one_offset_decides () =
  match record_cloud Rolling_calibrator.empty [ (0, -40); (1, -40) ] with
  | Rolling_calibrator.Updated { estimate; attempts; _ } ->
      check_eq ~show:string_of_int "one attempt" 1 attempts;
      check_eq ~show:string_of_int "in-game" 40 estimate.ingame_offset
  | Nothing_matched | Tied _ ->
      Printf.eprintf "FAIL one offset: not decided\n%!";
      exit 1

let () =
  test_chance_clouds_tie ();
  test_repeated_offset_moves ();
  test_one_offset_decides ();
  test_advances_radius ();
  test_jitter_spike_ignored ();
  test_window_cap_at_10 ();
  test_advance_convergence ();
  test_no_outlier_rejection ();
  test_parity_lock_unit ();
  test_console_b_electrode_success ();
  test_console_b_five_targets ();
  test_mgba_non_regression ();
  test_csf_half_frame_bump ();
  print_endline "rolling_calibrator: all passed"

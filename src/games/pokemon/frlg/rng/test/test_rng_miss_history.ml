(* Unit tests for the rolling calibration's miss history kept across runs:
   Frlg_rng.Rng_miss_history (age and length limits, the window in a run's
   terms), its place in Switch_rng_calibration's version 3 file (load/save
   round trip, version 2 and 1 files read with no history, record_timing_miss
   appending at the offsets the attempt used, with its candidates), and
   Rolling_calibrator.carry (the window and the offset scores). *)

open OUnit2
open Matchers
open Frlg_rng
module C = Switch_rng_calibration
module H = Rng_miss_history
module RC = Rolling_calibrator

type history_sample = H.sample = {
  boot_offset_ms : float;
  ingame_offset : int;
  recorded_at_s : float;
  candidates : (float * int) list;
}
[@@deriving test_matcher]

type window_sample = RC.sample = {
  implied_boot_offset_ms : float;
  implied_ingame_offset : int;
  candidates : (float * int) list;
}
[@@deriving test_matcher]

let json = Yojson.Safe.from_string
let day_s = 86_400.0
let now_s = 1_765_400_000.0

let sample ?(age_days = 0.0) boot ingame : H.sample =
  {
    boot_offset_ms = boot;
    ingame_offset = ingame;
    recorded_at_s = now_s -. (age_days *. day_s);
    candidates = [];
  }

(* A history sample with these offsets, whenever recorded. *)
let offsets boot ingame =
  match_history_sample ~boot_offset_ms:(float_equal boot)
    ~ingame_offset:(equal_to ~printer:string_of_int ingame)
    ~recorded_at_s:__ ~candidates:__

let in_run boot ingame =
  match_window_sample ~implied_boot_offset_ms:(float_equal boot)
    ~implied_ingame_offset:(equal_to ~printer:string_of_int ingame)
    ~candidates:__

let history = [ sample 363.0 (-99); sample ~age_days:1.0 351.5 (-98) ]
let history_offsets = [ offsets 363.0 (-99); offsets 351.5 (-98) ]

let entry : C.entry =
  {
    C.empty_entry with
    boot_offset_ms = 354;
    ingame_offsets = [ (Static_poke_flute, -99) ];
    miss_history = [ (Static_poke_flute, history) ];
    landing_parities = [];
    locations = [];
    egg_histories = [];
    updated_at = "2026-12-11T00:00:00Z";
  }

let with_temp_path f =
  let path = Filename.temp_file "gp_rng_miss_history_" ".json" in
  Sys.remove path;
  f path;
  if Sys.file_exists path then Sys.remove path

let count = equal_to ~printer:string_of_int

let fresh_tests =
  [
    ( "drops samples older than 14 days" >:: fun _ ->
      let stale = sample ~age_days:15.0 300.0 (-90) in
      assert_that
        (H.fresh ~now_s (history @ [ stale ]))
        (elements_are history_offsets) );
    ( "keeps the newest 10" >:: fun _ ->
      let many = List.init 12 (fun i -> sample (float_of_int i) i) in
      assert_that (H.fresh ~now_s many) (size_is H.max_samples) );
    ( "an entry's history is the fresh part" >:: fun _ ->
      assert_that
        (C.miss_history
           ~now_s:(now_s +. (13.5 *. day_s))
           entry Static_poke_flute)
        (elements_are [ offsets 363.0 (-99) ]) );
    ( "no fallback to the sequence started from" >:: fun _ ->
      assert_that (C.miss_history ~now_s entry Static_talk) is_empty );
  ]

let store_tests =
  [
    ( "json round trip" >:: fun _ ->
      let store = [ ("console-b", entry) ] in
      assert_that (C.of_json (C.to_json store)) (equal_to (Ok store)) );
    ( "save and load" >:: fun _ ->
      let store = [ ("console-b", entry) ] in
      with_temp_path (fun path ->
          assert_that (C.save ~path store) is_ok;
          assert_that (C.load ~path ()) (equal_to (Ok store))) );
    ( "no history, no key" >:: fun _ ->
      let member = Yojson.Safe.Util.member in
      assert_that
        (member "miss_history"
           (member "console-b"
              (member "consoles" (C.to_json [ ("console-b", C.empty_entry) ]))))
        (equal_to `Null) );
  ]

let no_history =
  is_ok_and_holds
    (elements_are
       [ field (fun (_, (e : C.entry)) -> e.miss_history) (equal_to []) ])

let version_tests =
  [
    ( "version 2 reads with no history" >:: fun _ ->
      assert_that
        (C.of_json
           (json
              {|{"version": 2, "consoles": {"console-b": {"boot_offset_ms": 354,
                 "seed_shift": 0, "ingame_offsets": {"static_poke_flute": -99},
                 "csf_offsets": {"static_poke_flute": 1.5}, "updated_at": ""}}}|}))
        no_history );
    ( "version 1 reads with no history" >:: fun _ ->
      assert_that
        (C.of_json
           (json
              {|{"version": 1, "consoles": {"console-b": {"boot_offset_ms": 754,
                 "seed_shift": 0, "ingame_offset": -22, "updated_at": ""}}}|}))
        no_history );
    ( "a sample missing a field is an error naming it" >:: fun _ ->
      assert_that
        (C.of_json
           (json
              {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 0,
                 "seed_shift": 0, "ingame_offsets": {}, "updated_at": "",
                 "miss_history": {"wild": [{"boot_offset_ms": 1.0}]}}}}|}))
        (is_error_and_holds (contains_substring "ingame_offset")) );
  ]

(* The attempt used boot 354 / in-game -99 (the saved ones); the miss implied
   boot 345.5 / in-game -97. *)
let miss window_size : H.miss =
  {
    boot_shift_ms = -8.5;
    ingame_shift = 2;
    candidate_shifts = [ (-8.5, 2); (25.0, -300) ];
    window_size;
  }

let history_of (e : C.entry) = C.miss_history ~now_s e Static_poke_flute

let record_tests =
  [
    ( "a miss joins the history at the offsets the attempt used" >:: fun _ ->
      with_temp_path (fun path ->
          let _ = C.save ~path [ ("console-b", entry) ] in
          let recorded =
            C.record_timing_miss ~path ~console_id:"console-b" ~miss:(miss 3)
              ~now_s Static_poke_flute ~boot_delta_ms:(-3) ~ingame_delta:1 ()
          in
          let moved =
            field
              (fun (e : C.entry) ->
                (e.boot_offset_ms, C.ingame_offset e Static_poke_flute))
              (equal_to (351, -98))
          in
          let appended =
            field history_of
              (elements_are (offsets 345.5 (-97) :: history_offsets))
          in
          assert_that recorded (is_ok_and_holds (all_of [ moved; appended ]));
          assert_that
            (C.load_console ~path ~console_id:"console-b" ())
            (is_ok_and_holds (is_some_and (all_of [ moved; appended ])))) );
    ( "a restarted window keeps one sample" >:: fun _ ->
      with_temp_path (fun path ->
          let _ = C.save ~path [ ("console-b", entry) ] in
          assert_that
            (C.record_timing_miss ~path ~console_id:"console-b" ~miss:(miss 1)
               ~now_s Static_poke_flute ~boot_delta_ms:0 ~ingame_delta:0 ())
            (is_ok_and_holds (field history_of (size_is 1)))) );
  ]

(* A plan whose base offsets are 100 ms / 5 advances: the run uses 454 / -94. *)
let window = H.window ~boot_base_ms:100 ~ingame_base:5 (history_of entry)

let carried =
  RC.carry RC.empty ~origin_boot_offset_ms:454 ~origin_ingame_offset:(-94)

let updated = function
  | RC.Updated { state; estimate; _ } -> Some (state, estimate)
  | Nothing_matched | Tied _ -> None

let record_near cal ~seed_delta_frames ~advance_delta =
  RC.record cal ~used_boot_offset_ms:454 ~used_ingame_offset:(-94)
    ~used_csf_offset:0.0
    ~hits:[ (seed_delta_frames, advance_delta) ]
  |> updated

let estimate_is expected =
  is_some_and
    (field
       (fun (_, (e : RC.estimate)) ->
         (e.sample_count, e.boot_offset_ms, e.ingame_offset))
       (equal_to expected))

let with_candidates =
  { (sample 363.0 (-99)) with candidates = [ (363.0, -99); (380.0, 200) ] }

let candidate_tests =
  [
    ( "candidates round trip" >:: fun _ ->
      assert_that
        (H.of_json ~ctx:"h" (H.to_json [ with_candidates ]))
        (equal_to (Ok [ with_candidates ])) );
    ( "a recorded miss keeps its candidates at the offsets used" >:: fun _ ->
      with_temp_path (fun path ->
          let _ = C.save ~path [ ("console-b", entry) ] in
          assert_that
            (C.record_timing_miss ~path ~console_id:"console-b" ~miss:(miss 3)
               ~now_s Static_poke_flute ~boot_delta_ms:0 ~ingame_delta:0 ())
            (is_ok_and_holds
               (field history_of
                  (matching
                     (fun l -> List.nth_opt l 0)
                     (field
                        (fun (s : H.sample) -> s.candidates)
                        (equal_to [ (345.5, -97); (379.0, -399) ])))))) );
    ( "a malformed candidate is an error" >:: fun _ ->
      assert_that
        (H.of_json ~ctx:"h"
           (json
              {|[{"boot_offset_ms": 1.0, "ingame_offset": 2,
                  "recorded_at_s": 3.0, "candidates": [[1.0]]}]|}))
        (is_error_and_holds (contains_substring "candidates")) );
  ]

let carry_tests =
  [
    ( "the window in the run's terms" >:: fun _ ->
      assert_that window
        (elements_are [ in_run 463.0 (-94); in_run 451.5 (-93) ]) );
    ( "a carried window holds the saved misses, and the scores them" >:: fun _ ->
      let cal = carried window in
      assert_that (RC.count cal) (count 2);
      assert_that
        (Rng_offset_scores.misses (RC.scores cal))
        (elements_are [ size_is 1; size_is 1 ]) );
    ( "a first miss joins the carried scores" >:: fun _ ->
      assert_that
        (record_near (carried window) ~seed_delta_frames:0 ~advance_delta:1)
        (estimate_is (3, 454, -94)) );
    ( "a carried sample of several in-game offsets waits as uncertain"
    >:: fun _ ->
      let w = H.window ~boot_base_ms:0 ~ingame_base:0 [ with_candidates ] in
      let cal = carried w in
      assert_that (Rng_offset_scores.misses (RC.scores cal)) (size_is 0);
      assert_that (RC.uncertain_count cal) (equal_to 1) );
    ( "a carried sample of one in-game offset joins the scores" >:: fun _ ->
      let one =
        { with_candidates with candidates = [ (363.0, -99); (380.0, -99) ] }
      in
      let w = H.window ~boot_base_ms:0 ~ingame_base:0 [ one ] in
      assert_that
        (Rng_offset_scores.misses (RC.scores (carried w)))
        (elements_are [ size_is 2 ]) );
    ( "a far first miss keeps the carried misses" >:: fun _ ->
      assert_that
        (record_near (carried window) ~seed_delta_frames:60 ~advance_delta:0)
        (is_some_and
           (field (fun (_, (e : RC.estimate)) -> e.sample_count) (count 3))) );
  ]

let () =
  run_test_tt_main
    ("rng_miss_history"
    >::: fresh_tests @ store_tests @ version_tests @ record_tests
         @ candidate_tests @ carry_tests)

(* Unit tests for the rolling calibration's miss history kept across runs:
   Frlg_rng.Rng_miss_history (age and length limits, the window in a run's
   terms), its place in Switch_rng_calibration's version 3 file (load/save
   round trip, version 2 and 1 files read with no history, record_timing_miss
   appending at the offsets the attempt used), and
   Rolling_calibrator.carry. *)

open Frlg_rng
module C = Switch_rng_calibration
module H = Rng_miss_history
module RC = Rolling_calibrator

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq label actual expected =
  if actual <> expected then fail (label ^ ": mismatch")

let json = Yojson.Safe.from_string
let day_s = 86_400.0
let now_s = 1_765_400_000.0

let sample ?(age_days = 0.0) boot ingame : H.sample =
  {
    boot_offset_ms = boot;
    ingame_offset = ingame;
    recorded_at_s = now_s -. (age_days *. day_s);
  }

let history = [ sample 363.0 (-99); sample ~age_days:1.0 351.5 (-98) ]

let entry : C.entry =
  {
    C.empty_entry with
    boot_offset_ms = 354;
    ingame_offsets = [ (Static_poke_flute, -99) ];
    miss_history = [ (Static_poke_flute, history) ];
    updated_at = "2026-12-11T00:00:00Z";
  }

let with_temp_path f =
  let path = Filename.temp_file "gp_rng_miss_history_" ".json" in
  Sys.remove path;
  f path;
  if Sys.file_exists path then Sys.remove path

let test_fresh () =
  let stale = sample ~age_days:15.0 300.0 (-90) in
  assert_eq "drops samples older than 14 days"
    (H.fresh ~now_s (history @ [ stale ]))
    history;
  let many = List.init 12 (fun i -> sample (float_of_int i) i) in
  assert_eq "keeps the newest 10"
    (List.length (H.fresh ~now_s many))
    H.max_samples;
  assert_eq "entry history is fresh"
    (C.miss_history ~now_s:(now_s +. (13.5 *. day_s)) entry Static_poke_flute)
    [ sample 363.0 (-99) ];
  assert_eq "no fallback to the sequence started from"
    (C.miss_history ~now_s entry Static_talk)
    []

let test_round_trip () =
  let store = [ ("console-b", entry) ] in
  assert_eq "json round trip" (C.of_json (C.to_json store)) (Ok store);
  with_temp_path (fun path ->
      assert_eq "save" (C.save ~path store) (Ok ());
      assert_eq "load" (C.load ~path ()) (Ok store));
  assert_eq "no history, no key"
    (Yojson.Safe.Util.member "miss_history"
       (Yojson.Safe.Util.member "console-b"
          (Yojson.Safe.Util.member "consoles"
             (C.to_json [ ("console-b", C.empty_entry) ]))))
    `Null

let test_old_versions () =
  let v2 =
    json
      {|{"version": 2, "consoles": {"console-b": {"boot_offset_ms": 354,
         "seed_shift": 0, "ingame_offsets": {"static_poke_flute": -99},
         "csf_offsets": {"static_poke_flute": 1.5}, "updated_at": ""}}}|}
  in
  (match C.of_json v2 with
  | Ok [ (_, e) ] -> assert_eq "v2 reads with no history" e.miss_history []
  | _ -> fail "v2 should decode");
  let v1 =
    json
      {|{"version": 1, "consoles": {"console-b": {"boot_offset_ms": 754,
         "seed_shift": 0, "ingame_offset": -22, "updated_at": ""}}}|}
  in
  match C.of_json v1 with
  | Ok [ (_, e) ] -> assert_eq "v1 reads with no history" e.miss_history []
  | _ -> fail "v1 should decode"

let test_bad_history () =
  let bad =
    json
      {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 0,
         "seed_shift": 0, "ingame_offsets": {}, "updated_at": "",
         "miss_history": {"wild": [{"boot_offset_ms": 1.0}]}}}}|}
  in
  assert_eq "missing sample field" (C.of_json bad)
    (Error "consoles.console-b.miss_history.wild[]: missing ingame_offset")

(* The attempt used boot 354 / in-game -99 (the saved ones); the miss implied
   boot 345.5 / in-game -97. *)
let miss window : H.miss = { boot_shift_ms = -8.5; ingame_shift = 2; window }

let test_record () =
  with_temp_path (fun path ->
      let _ = C.save ~path [ ("console-b", entry) ] in
      let recorded =
        C.record_timing_miss ~path ~console_id:"console-b" ~miss:(miss 3) ~now_s
          Static_poke_flute ~boot_delta_ms:(-3) ~ingame_delta:1 ()
      in
      let added = sample 345.5 (-97) in
      let expected =
        {
          (C.refine_timing Static_poke_flute entry ~boot_delta_ms:(-3)
             ~ingame_delta:1)
          with
          miss_history = [ (Static_poke_flute, added :: history) ];
        }
      in
      assert_eq "appends at the offsets used" recorded (Ok expected);
      assert_eq "persisted"
        (C.load_console ~path ~console_id:"console-b" ())
        (Ok (Some expected));
      let restarted =
        C.record_timing_miss ~path ~console_id:"console-b" ~miss:(miss 1) ~now_s
          Static_poke_flute ~boot_delta_ms:0 ~ingame_delta:0 ()
      in
      match restarted with
      | Ok e ->
          assert_eq "a restarted window keeps one sample"
            (List.length (C.miss_history ~now_s e Static_poke_flute))
            1
      | Error e -> fail e)

let test_window_and_carry () =
  (* A plan whose base offsets are 100 ms / 5 advances: the run uses 454 /
     -94. *)
  let window =
    H.window ~boot_base_ms:100 ~ingame_base:5
      (C.miss_history ~now_s entry Static_poke_flute)
  in
  assert_eq "window in run terms" window
    [
      { RC.implied_boot_offset_ms = 463.0; implied_ingame_offset = -94 };
      { RC.implied_boot_offset_ms = 451.5; implied_ingame_offset = -93 };
    ];
  let carried = RC.carry RC.empty window in
  assert_eq "carried count" (RC.count carried) 2;
  let record cal ~seed_delta_frames ~advance_delta =
    RC.record cal ~used_boot_offset_ms:454 ~used_ingame_offset:(-94)
      ~used_csf_offset:0.0 ~seed_delta_frames ~advance_delta
  in
  (match record carried ~seed_delta_frames:0 ~advance_delta:1 with
  | Accepted { estimate; _ } ->
      assert_eq "first miss averages with the carried ones"
        (estimate.sample_count, estimate.boot_offset_ms, estimate.ingame_offset)
        (3, 456, -94)
  | Rejected_outlier _ -> fail "a near miss is not an outlier");
  match record carried ~seed_delta_frames:60 ~advance_delta:0 with
  | Accepted { estimate; _ } ->
      assert_eq "a far first miss drops the carried window"
        estimate.sample_count 1
  | Rejected_outlier _ -> fail "a carried window never rejects"

let () =
  test_fresh ();
  test_round_trip ();
  test_old_versions ();
  test_bad_history ();
  test_record ();
  test_window_and_carry ();
  print_endline "OK"

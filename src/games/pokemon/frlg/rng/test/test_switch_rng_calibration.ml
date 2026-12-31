(* Typed R28 unit tests for Frlg_rng.Switch_rng_calibration: the version 3
   JSON codec (one in-game offset per press sequence; the miss history is in
   test_rng_miss_history), the version 1
   migration, validation errors, pure refine_offset and refine_timing math per
   press sequence (including 16-bit wraparound), Rng_timings.calibrations
   conversion, and file load/save/miss persistence under a temporary
   directory. *)

open Frlg_rng
module C = Switch_rng_calibration

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq label actual expected =
  if actual <> expected then fail (label ^ ": mismatch")

let json = Yojson.Safe.from_string

let entry_a : C.entry =
  {
    boot_offset_ms = -50;
    seed_shift = 0x0008;
    ingame_offsets = [ (Wild, -22); (Static_poke_flute, 3) ];
    csf_offsets = [];
    miss_history = [];
    landing_parities = [];
    locations = [];
    egg_histories = [];
    updated_at = "2026-11-27T00:00:00Z";
  }

let entry_b : C.entry =
  {
    boot_offset_ms = 17;
    seed_shift = 0xfffc;
    ingame_offsets = [ (Gift, 4); (Static_talk, 2) ];
    csf_offsets = [];
    miss_history = [];
    landing_parities = [];
    locations = [];
    egg_histories = [];
    updated_at = "2026-11-27T01:23:45Z";
  }

let test_json_roundtrip () =
  let store =
    C.upsert
      (C.upsert [] ~console_id:"switch-b" entry_b)
      ~console_id:"switch-a" entry_a
  in
  assert_eq "round-trip store" (C.of_json (C.to_json store)) (Ok store);
  assert_eq "find switch-a" (C.find store ~console_id:"switch-a") (Some entry_a);
  assert_eq "find switch-b trimmed"
    (C.find store ~console_id:" switch-b ")
    (Some entry_b);
  assert_eq "find missing" (C.find store ~console_id:"switch-c") None

let test_encode_v3 () =
  let expected =
    json
      {|{"version": 3, "consoles": {"switch-a": {"boot_offset_ms": -50,
         "seed_shift": 8,
         "ingame_offsets": {"wild": -22, "static_poke_flute": 3},
         "updated_at": "2026-11-27T00:00:00Z"}}}|}
  in
  assert_eq "encodes version 3 with per-sequence offsets"
    (C.to_json [ ("switch-a", entry_a) ])
    expected

let test_decode_v2 () =
  let decoded =
    C.of_json
      (json
         {|{"version": 2, "consoles": {"switch-b": {"boot_offset_ms": 17,
            "seed_shift": 65532,
            "ingame_offsets": {"static_talk": 2, "gift": 4},
            "updated_at": "2026-11-27T01:23:45Z"}}}|})
  in
  assert_eq "decodes version 2, offsets in sequence order" decoded
    (Ok [ ("switch-b", entry_b) ]);
  let no_offsets =
    C.of_json
      (json
         {|{"version": 2, "consoles": {"switch-c": {"boot_offset_ms": 5,
            "seed_shift": 0, "ingame_offsets": {}, "updated_at": ""}}}|})
  in
  assert_eq "empty ingame_offsets"
    (Result.map (fun s -> C.find s ~console_id:"switch-c") no_offsets)
    (Ok (Some { C.empty_entry with boot_offset_ms = 5 }))

let test_decode_v1_migration () =
  let v1 =
    json
      {|{"version": 1, "consoles": {"console-b": {"boot_offset_ms": 754,
         "seed_shift": 0, "ingame_offset": -22,
         "updated_at": "2026-11-27T16:23:00Z"}}}|}
  in
  let migrated : C.entry =
    {
      boot_offset_ms = 754;
      seed_shift = 0;
      ingame_offsets = [ (Wild, -22) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-27T16:23:00Z";
    }
  in
  assert_eq "v1 ingame_offset goes under wild" (C.of_json v1)
    (Ok [ ("console-b", migrated) ]);
  assert_eq "v1 re-encodes as version 3"
    (Result.map C.to_json (C.of_json v1))
    (Ok
       (json
          {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
             "seed_shift": 0, "ingame_offsets": {"wild": -22},
             "updated_at": "2026-11-27T16:23:00Z"}}}|}))

let test_json_validation () =
  assert_eq "unsupported version"
    (C.of_json (json {|{"version": 99, "consoles": {}}|}))
    (Error "unsupported calibration version 99 (expected 1..3)");
  assert_eq "seed_shift out of range"
    (C.of_json
       (json
          {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0,
             "seed_shift": 70000, "ingame_offsets": {}, "updated_at": ""}}}|}))
    (Error "consoles.switch-a.seed_shift is 70000, not 0..65535");
  assert_eq "missing field"
    (C.of_json
       (json {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0}}}|}))
    (Error "consoles.switch-a.seed_shift is missing.");
  assert_eq "v2 without ingame_offsets"
    (C.of_json
       (json
          {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0,
             "seed_shift": 0, "ingame_offset": 3, "updated_at": ""}}}|}))
    (Error "consoles.switch-a.ingame_offsets is missing.");
  assert_eq "unknown press sequence"
    (C.of_json
       (json
          {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0,
             "seed_shift": 0, "ingame_offsets": {"fishing": 1},
             "updated_at": ""}}}|}))
    (Error "consoles.switch-a.ingame_offsets: unknown press sequence fishing");
  assert_eq "unknown press sequence in csf_offsets names csf_offsets"
    (C.of_json
       (json
          {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0,
             "seed_shift": 0, "ingame_offsets": {},
             "csf_offsets": {"fishing": 0.5}, "updated_at": ""}}}|}))
    (Error "consoles.switch-a.csf_offsets: unknown press sequence fishing");
  assert_eq "v1 without ingame_offset"
    (C.of_json
       (json
          {|{"version": 1, "consoles": {"switch-a": {"boot_offset_ms": 0,
             "seed_shift": 0, "updated_at": ""}}}|}))
    (Error "consoles.switch-a.ingame_offset is missing.")

let test_ingame_offset_lookup () =
  assert_eq "wild" (C.ingame_offset entry_a Wild) (-22);
  assert_eq "poke flute" (C.ingame_offset entry_a Static_poke_flute) 3;
  assert_eq "missing gift reads 0" (C.ingame_offset entry_a Gift) 0;
  assert_eq "missing talk reads 0, not wild's"
    (C.ingame_offset entry_a Static_talk)
    0;
  let set = C.with_ingame_offset entry_a Gift 7 in
  assert_eq "with_ingame_offset keeps order and the others" set.ingame_offsets
    [ (Wild, -22); (Gift, 7); (Static_poke_flute, 3) ]

let test_refine_offset () =
  (* Landing 4 seeds late and 5 advances late -> seed_shift +4, wild -5. *)
  let initial : C.entry =
    {
      boot_offset_ms = -33;
      seed_shift = 2;
      ingame_offsets = [ (Wild, 1); (Gift, 9) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-26T00:00:00Z";
    }
  in
  let late_miss : C.miss_observation =
    {
      target_seed = 0x1000;
      observed_seed = 0x1004;
      target_advance = 1200;
      observed_advance = 1205;
    }
  in
  let refined =
    C.refine_offset ~updated_at:"2026-11-27T00:00:00Z" Wild initial late_miss
  in
  assert_eq "late miss refines wild only" refined
    {
      boot_offset_ms = -33;
      seed_shift = 6;
      ingame_offsets = [ (Wild, -4); (Gift, 9) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-27T00:00:00Z";
    };
  (* Landing early with 16-bit seed wraparound: 0x0001 -> 0xffff (-2 mod 65536). *)
  let early_miss : C.miss_observation =
    {
      target_seed = 0x0001;
      observed_seed = 0xffff;
      target_advance = 1200;
      observed_advance = 1193;
    }
  in
  let wrapped = C.refine_offset Static_talk C.empty_entry early_miss in
  assert_eq "early wraparound seed_shift" wrapped.seed_shift 0xfffe;
  assert_eq "early advance static_talk" wrapped.ingame_offsets
    [ (Static_talk, 7) ];
  let exact : C.miss_observation =
    {
      target_seed = 0x1234;
      observed_seed = 0x1234;
      target_advance = 1500;
      observed_advance = 1500;
    }
  in
  assert_eq "exact hit unchanged" (C.refine_offset Wild refined exact) refined

let test_to_calibrations () =
  assert_eq "empty entry -> no_calibrations"
    (C.to_calibrations Wild C.empty_entry)
    Rng_timings.no_calibrations;
  (* -50 ms / 16.6667 ms/frame = -3 frames. *)
  assert_eq "wild's offset"
    (C.to_calibrations Wild entry_a)
    { seed_offset = -3.0; csf_offset = 0.0; ingame_offset = -22.0 };
  assert_eq "poke flute's offset"
    (C.to_calibrations Static_poke_flute entry_a)
    { seed_offset = -3.0; csf_offset = 0.0; ingame_offset = 3.0 };
  assert_eq "gift unlearned"
    (C.to_calibrations Gift entry_a)
    { seed_offset = -3.0; csf_offset = 0.0; ingame_offset = 0.0 }

let with_temp_path f =
  let dir = Filename.temp_file "gp_switch_cal_" "" in
  Sys.remove dir;
  let nested = Filename.concat dir "nested" in
  let path = Filename.concat nested "cal.json" in
  f path;
  if Sys.file_exists path then Sys.remove path;
  if Sys.file_exists nested then Sys.rmdir nested;
  if Sys.file_exists dir then Sys.rmdir dir

let test_file_persistence () =
  with_temp_path (fun path ->
      assert_eq "missing file loads empty" (C.load ~path ()) (Ok []);
      assert_eq "missing console returns None"
        (C.load_console ~path ~console_id:"switch-a" ())
        (Ok None);
      let obs : C.miss_observation =
        {
          target_seed = 0x08f5;
          observed_seed = 0x08f9;
          target_advance = 1500;
          observed_advance = 1503;
        }
      in
      let expected : C.entry =
        {
          boot_offset_ms = 0;
          seed_shift = 4;
          ingame_offsets = [ (Gift, -3) ];
          csf_offsets = [];
          miss_history = [];
          landing_parities = [];
          locations = [];
          egg_histories = [];
          updated_at = "2026-11-27T08:00:00Z";
        }
      in
      assert_eq "record_miss creates file and returns refined entry"
        (C.record_miss ~path ~console_id:"switch-a"
           ~updated_at:"2026-11-27T08:00:00Z" Gift obs)
        (Ok expected);
      assert_eq "load_console reads back persisted entry"
        (C.load_console ~path ~console_id:"switch-a" ())
        (Ok (Some expected));
      let obs2 : C.miss_observation =
        {
          target_seed = 0x08f9;
          observed_seed = 0x08f8;
          target_advance = 1500;
          observed_advance = 1498;
        }
      in
      assert_eq "second miss accumulates, gift kept"
        (C.record_miss ~path ~console_id:"switch-a"
           ~updated_at:"2026-11-27T08:05:00Z" Wild obs2)
        (Ok
           {
             boot_offset_ms = 0;
             seed_shift = 3;
             ingame_offsets = [ (Wild, 2); (Gift, -3) ];
             csf_offsets = [];
             miss_history = [];
             landing_parities = [];
             locations = [];
             egg_histories = [];
             updated_at = "2026-11-27T08:05:00Z";
           }))

let test_refine_timing_and_record () =
  let initial : C.entry =
    {
      boot_offset_ms = -50;
      seed_shift = 4;
      ingame_offsets = [ (Wild, -22) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-26T00:00:00Z";
    }
  in
  assert_eq "refine_timing updates boot and its sequence only"
    (C.refine_timing ~updated_at:"2026-11-27T09:00:00Z" ~now_s:0.0
       Static_poke_flute initial ~boot_delta_ms:(-17) ~ingame_delta:3)
    {
      boot_offset_ms = -67;
      seed_shift = 4;
      ingame_offsets = [ (Wild, -22); (Static_poke_flute, 3) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-27T09:00:00Z";
    };
  with_temp_path (fun path ->
      let v1 =
        {|{"version": 1, "consoles": {"switch-b": {"boot_offset_ms": 754,
           "seed_shift": 0, "ingame_offset": -22, "updated_at": ""}}}|}
      in
      Sys.mkdir (Filename.dirname (Filename.dirname path)) 0o755;
      Sys.mkdir (Filename.dirname path) 0o755;
      Out_channel.with_open_text path (fun oc -> output_string oc v1);
      let expected : C.entry =
        {
          boot_offset_ms = 754;
          seed_shift = 0;
          ingame_offsets = [ (Wild, -22); (Static_poke_flute, 25) ];
          csf_offsets = [];
          miss_history = [];
          landing_parities = [];
          locations = [];
          egg_histories = [];
          updated_at = "";
        }
      in
      assert_eq "record_timing_miss on a v1 file keeps wild"
        (C.record_timing_miss ~path ~console_id:"switch-b" ~now_s:0.0
           Static_poke_flute ~boot_delta_ms:0 ~ingame_delta:25 ())
        (Ok expected);
      assert_eq "saved as version 3"
        (Result.map
           (fun j -> Yojson.Safe.Util.member "version" j)
           (Repo_io.Json_file.read path))
        (Ok (`Int 3));
      assert_eq "load_console reads back timing miss"
        (C.load_console ~path ~console_id:"switch-b" ())
        (Ok (Some expected)))

(* The Super Rod keeps its own in-game offset, apart from Sweet Scent's. *)
let test_super_rod_sequence () =
  let decoded =
    C.of_json
      (json
         {|{"version": 2, "consoles": {"switch-b": {"boot_offset_ms": 764,
            "seed_shift": 0, "ingame_offsets": {"wild": -22, "super_rod": 16},
            "updated_at": ""}}}|})
  in
  let offset fishing =
    Result.map
      (fun s ->
        Option.map
          (fun e -> C.ingame_offset e (Frlg_rng.Press_sequence.wild ~fishing))
          (C.find s ~console_id:"switch-b"))
      decoded
  in
  assert_eq "super_rod offset" (offset true) (Ok (Some 16));
  assert_eq "wild offset kept apart" (offset false) (Ok (Some (-22)))

(* The CSF the rolling calibration left is kept per sequence: written under
   "csf_offsets" (left out when none), read back, an integer read as a float,
   and record_csf sets it without touching the in-game offsets. *)
let test_csf_offsets () =
  let with_csf = C.with_csf_offset entry_a Super_rod 0.5 in
  assert_eq "csf lookup" (C.csf_offset with_csf Super_rod) (Some 0.5);
  assert_eq "csf missing" (C.csf_offset with_csf Wild) None;
  let store = [ ("switch-a", with_csf) ] in
  assert_eq "csf round-trip" (C.of_json (C.to_json store)) (Ok store);
  let decoded =
    C.of_json
      (json
         {|{"version": 2, "consoles": {"switch-a": {"boot_offset_ms": 0,
            "seed_shift": 0, "ingame_offsets": {"super_rod": -5},
            "csf_offsets": {"super_rod": 1}, "updated_at": ""}}}|})
  in
  assert_eq "integer csf read as float"
    (Result.map
       (fun st ->
         Option.bind (C.find st ~console_id:"switch-a") (fun e ->
             C.csf_offset e Super_rod))
       decoded)
    (Ok (Some 1.0));
  with_temp_path (fun path ->
      let _ = C.save ~path [ ("switch-a", entry_a) ] in
      assert_eq "record_csf"
        (C.record_csf ~path ~console_id:"switch-a" Super_rod (-0.5))
        (Ok (C.with_csf_offset entry_a Super_rod (-0.5)));
      assert_eq "record_csf persisted"
        (C.load_console ~path ~console_id:"switch-a" ())
        (Ok (Some (C.with_csf_offset entry_a Super_rod (-0.5)))))

let () =
  test_json_roundtrip ();
  test_encode_v3 ();
  test_decode_v2 ();
  test_decode_v1_migration ();
  test_json_validation ();
  test_ingame_offset_lookup ();
  test_refine_offset ();
  test_to_calibrations ();
  test_file_persistence ();
  test_refine_timing_and_record ();
  test_super_rod_sequence ();
  test_csf_offsets ();
  print_endline "OK"

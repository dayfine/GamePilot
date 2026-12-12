(* Rng_miss_calibration's ambiguous misses (the fork's update_history): a
   Summary read without stats matches many states, so the miss waits among the
   calibrator's uncertain attempts, nothing persisted and the next target's
   seed bumped a frame; a later exact read commits both attempts' hits into
   the rolling window and the console's miss history. *)

open Frlg_actions
module R = Frlg_rng
module RC = Frlg_rng.Rolling_calibrator

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let plan =
  Result.get_ok
    (Static_rng.decode ~fallback
       (obj {|{"species": "zapdos", "frame_model": "switch"}|}))

let tgt = Result.get_ok (Static_rng.target plan)

let target : Rng_miss_calibration.target =
  {
    seeds = plan.seeds;
    seed_shift = plan.seed_shift;
    seed = tgt.seed;
    delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
  }

(* Zapdos from the row after the target's, 15 advances late. *)
let miss_obs ~with_stats =
  let delays, seeds =
    Result.get_ok
      (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
         ~seed_shift:plan.seed_shift)
  in
  let idx =
    Option.get
      (R.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:tgt.seed
         ~table_delay_ms:tgt.table_delay_ms)
  in
  let gen =
    R.Pokemon_generation.pokemon_of_state
      (R.Rng_state.of_seed
         ~seed:seeds.(idx + 1)
         ~advance:(tgt.advance + 15) Method1)
  in
  let db = Result.get_ok (R.Base_stats.load ()) in
  let zapdos = Option.get (R.Base_stats.find db "zapdos") in
  let stats =
    R.Base_stats.compute_stats ~base:zapdos.base ~nature:gen.nature ~ivs:gen.ivs
      ~level:50
  in
  {
    R.Rng_miss_search.nature = Some gen.nature;
    gender = Genderless;
    level = 50;
    stats = (if with_stats then Some stats else None);
  }

let calibrate ~logs ~cal_path calibrator obs =
  Rng_miss_calibration.report_and_calibrate
    ~log:(fun s -> logs := s :: !logs)
    ~label:"Static RNG" ~species:"zapdos" ~encounter:Method1 ~target
    ~persistence:
      {
        path = Some cal_path;
        console_id = "console-b";
        press_sequence = Static_talk;
        saved_entry = None;
        now_s = 0.0;
      }
    (Rng_miss_calibration.rolling ~calibrator ~used_boot_offset_ms:0
       ~used_ingame_offset:0 ~used_csf_offset:0.0)
    obs

let logged logs prefix =
  List.exists (fun s -> String.starts_with ~prefix s) !logs

let test_ambiguous_then_exact () =
  let cal_path = Filename.temp_file "gp_uncertain_cal_" ".json" in
  Sys.remove cal_path;
  let logs = ref [] in
  let cal, est =
    calibrate ~logs ~cal_path RC.empty (miss_obs ~with_stats:false)
  in
  check_eq ~show:string_of_bool "ambiguous miss commits nothing" true
    (est = None);
  check_eq ~show:string_of_int "one uncertain attempt" 1
    (R.Rng_uncertain_history.length (RC.uncertain cal));
  check_eq ~show:string_of_int "window still empty" 0 (RC.count cal);
  check_eq ~show:string_of_bool "nothing persisted" false
    (Sys.file_exists cal_path);
  check_eq ~show:string_of_bool "tie logged" true
    (logged logs "Static RNG: more than 1 possible advances value hit");
  check_eq ~show:string_of_int "next attempt's seed one frame later" 17
    (Rng_miss_calibration.attempt_boot_offset_ms cal 0);
  let cal, est = calibrate ~logs ~cal_path cal (miss_obs ~with_stats:true) in
  let est = Option.get est in
  check_eq ~show:string_of_int "both attempts in the window" 2 est.sample_count;
  check_eq ~show:string_of_int "uncertain cleared" 0
    (R.Rng_uncertain_history.length (RC.uncertain cal));
  check_eq ~show:string_of_int "ingame offset from the -15 miss" (-15)
    est.ingame_offset;
  check_eq ~show:string_of_bool "commit logged" true
    (logged logs "Static RNG: hits from previous 2 attempt(s)");
  let persisted =
    Option.get
      (Result.get_ok
         (R.Switch_rng_calibration.load_console ~path:cal_path
            ~console_id:"console-b" ()))
  in
  check_eq ~show:string_of_int "two misses in the console's history" 2
    (List.length
       (R.Switch_rng_calibration.miss_history ~now_s:0.0 persisted Static_talk));
  check_eq ~show:string_of_int "persisted boot offset is the estimate's"
    est.boot_offset_ms persisted.boot_offset_ms;
  check_eq ~show:string_of_int "persisted in-game offset" (-15)
    (R.Switch_rng_calibration.ingame_offset persisted Static_talk);
  Sys.remove cal_path

let () =
  test_ambiguous_then_exact ();
  print_endline "test_rng_miss_uncertain: ok"

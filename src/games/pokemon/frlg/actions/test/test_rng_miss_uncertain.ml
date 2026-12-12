(* Rng_miss_calibration's ambiguous misses (the fork's update_history): a
   Summary read without stats matches many states, so the miss waits among the
   calibrator's uncertain attempts, nothing persisted and the next target's
   seed bumped a frame; a later exact read commits both attempts' hits into
   the rolling window and the console's miss history. Then the Rare Candy
   refinement (the fork's refine_calibration_with_rare_candy) on fake game
   steps: a candy's Lv 51 reading decides the miss at once; a failed candy, an
   unread Summary or the last candy force the decision. *)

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
let miss_obs ?(level = 50) ~with_stats () =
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
      ~level
  in
  {
    R.Rng_miss_search.nature = Some gen.nature;
    gender = Genderless;
    level;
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
    calibrate ~logs ~cal_path RC.empty (miss_obs ~with_stats:false ())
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
  let cal, est = calibrate ~logs ~cal_path cal (miss_obs ~with_stats:true ()) in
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

(* Fake candies: [used] counts them; [ok] says whether one works; the reading
   after the n-th is [reading n]. *)
let fake_game_steps ?(ok = true) ~used reading : Rng_candy_refinement.game_steps
    =
  {
    use_rare_candy =
      (fun ~slot ->
        check_eq ~show:string_of_int "candy slot" 2 slot;
        if ok then incr used;
        ok);
    read_miss =
      (fun ~slot:_ ->
        Option.map
          (fun observation : Rng_miss_calibration.summary_miss ->
            { species = Some "zapdos"; observation })
          (reading !used));
  }

let refine ?(max_rare_candies = 3) steps obs =
  Rng_candy_refinement.calibrate ~log:ignore ~label:"Static RNG"
    ~species:"zapdos" ~encounter:Method1 ~target
    ~candies:{ max_rare_candies; steps; slot = 2 }
    (Rng_miss_calibration.rolling ~calibrator:RC.empty ~used_boot_offset_ms:0
       ~used_ingame_offset:0 ~used_csf_offset:0.0)
    obs

let uncertain cal = R.Rng_uncertain_history.length (RC.uncertain cal)
let ambiguous = miss_obs ~with_stats:false ()

(* One candy: the Lv 51 stats leave the one state, committed at once. *)
let test_candy_decides () =
  let used = ref 0 in
  let steps =
    fake_game_steps ~used (fun n ->
        Some (miss_obs ~level:(50 + n) ~with_stats:true ()))
  in
  let cal, est = refine steps ambiguous in
  check_eq ~show:string_of_int "candies used" 1 !used;
  check_eq ~show:string_of_int "committed" 1
    (Option.fold ~none:0 ~some:(fun (e : RC.estimate) -> e.sample_count) est);
  check_eq ~show:string_of_int "nothing uncertain" 0 (uncertain cal)

(* Readings that never tell the states apart: the last candy forces a tie. *)
let test_last_candy_forces () =
  let used = ref 0 in
  let steps =
    fake_game_steps ~used (fun n ->
        Some (miss_obs ~level:(50 + n) ~with_stats:false ()))
  in
  let cal, est = refine ~max_rare_candies:2 steps ambiguous in
  check_eq ~show:string_of_int "candies used" 2 !used;
  check_eq ~show:string_of_bool "nothing committed" true (est = None);
  check_eq ~show:string_of_int "kept uncertain" 1 (uncertain cal)

let test_failed_candy_forces () =
  let used = ref 0 in
  let steps = fake_game_steps ~ok:false ~used (fun _ -> None) in
  let cal, est = refine steps ambiguous in
  check_eq ~show:string_of_int "candies used" 0 !used;
  check_eq ~show:string_of_bool "nothing committed" true (est = None);
  check_eq ~show:string_of_int "kept uncertain" 1 (uncertain cal)

let test_unread_summary_forces () =
  let used = ref 0 in
  let cal, _ = refine (fake_game_steps ~used (fun _ -> None)) ambiguous in
  check_eq ~show:string_of_int "candies used" 1 !used;
  check_eq ~show:string_of_int "kept uncertain" 1 (uncertain cal)

(* An exact reading is one state: no candy. *)
let test_determined_uses_none () =
  let used = ref 0 in
  let _, est =
    refine
      (fake_game_steps ~used (fun _ -> None))
      (miss_obs ~with_stats:true ())
  in
  check_eq ~show:string_of_int "candies used" 0 !used;
  check_eq ~show:string_of_bool "committed" true (est <> None)

let () =
  test_ambiguous_then_exact ();
  test_candy_decides ();
  test_last_candy_forces ();
  test_failed_candy_forces ();
  test_unread_summary_forces ();
  test_determined_uses_none ();
  print_endline "test_rng_miss_uncertain: ok"

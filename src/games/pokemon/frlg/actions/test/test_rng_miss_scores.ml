(* Rng_miss_calibration's misses by the fork's update_history: a Summary read
   without stats matches many states of several advances, a tie held as
   uncertain with the offsets kept; a later exact read decides both, each
   committing its state nearest the exact one to the scores and the console's
   history. Then the Rare Candy refinement (the fork's
   refine_calibration_with_rare_candy) on fake game steps: a candy's Lv 51
   reading decides the miss at once; a failed candy, an unread Summary or the
   last candy force the decision (a tie, held); console B's gate11 attempt 2 (a
   Raikou whose 8 states show the same stats through Lv 60) stops after one
   candy, not ten; a wild Ekans miss read without stats stops after one
   candy. *)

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

let calibrate ?location ~logs ~cal_path calibrator obs =
  Rng_miss_calibration.report_and_calibrate
    ~log:(fun s -> logs := s :: !logs)
    ~label:"Static RNG" ~species:"zapdos" ~encounter:Method1 ~target
    ~persistence:
      {
        path = Some cal_path;
        console_id = "console-b";
        press_sequence = Static_talk;
        location;
        saved_entry = None;
        now_s = 0.0;
      }
    (Rng_miss_calibration.rolling ~calibrator ~used_boot_offset_ms:0
       ~used_ingame_offset:0 ~used_csf_offset:0.0)
    obs

let logged logs prefix =
  List.exists (fun s -> String.starts_with ~prefix s) !logs

let test_ambiguous_then_exact () =
  let cal_path = Filename.temp_file "gp_scores_cal_" ".json" in
  Sys.remove cal_path;
  let logs = ref [] in
  let cal, est =
    calibrate ~logs ~cal_path RC.empty (miss_obs ~with_stats:false ())
  in
  check_eq ~show:string_of_bool "the tie keeps the offsets" true (est = None);
  check_eq ~show:string_of_int "held as uncertain" 1 (RC.uncertain_count cal);
  check_eq ~show:string_of_int "nothing scored" 0
    (List.length (R.Rng_offset_scores.misses (RC.scores cal)));
  check_eq ~show:string_of_bool "the fork's tie logged" true
    (logged logs "Static RNG: More than 1 possible advances value hit");
  let cal, est = calibrate ~logs ~cal_path cal (miss_obs ~with_stats:true ()) in
  let est = Option.get est in
  check_eq ~show:string_of_int "both misses in the window" 2 est.sample_count;
  check_eq ~show:string_of_int "uncertain cleared" 0 (RC.uncertain_count cal);
  check_eq ~show:string_of_int "in-game offset from the agreeing -15" (-15)
    est.ingame_offset;
  check_eq ~show:string_of_int "boot offset a frame earlier" (-17)
    est.boot_offset_ms;
  check_eq ~show:string_of_bool "estimate logged" true
    (logged logs "Static RNG calibration (");
  let persisted =
    Option.get
      (Result.get_ok
         (R.Switch_rng_calibration.load_console ~path:cal_path
            ~console_id:"console-b" ()))
  in
  let history =
    R.Switch_rng_calibration.miss_history ~now_s:0.0 persisted Static_talk
  in
  check_eq ~show:string_of_int "two misses in the console's history" 2
    (List.length history);
  check_eq ~show:string_of_int "the ambiguous one keeps its committed state" 1
    (List.length (List.nth history 1).candidates);
  (* The decision moves the saved offsets once, by the estimate's change. *)
  check_eq ~show:string_of_int "persisted boot offset" est.boot_offset_ms
    persisted.boot_offset_ms;
  check_eq ~show:string_of_int "persisted in-game offset" est.ingame_offset
    (R.Switch_rng_calibration.ingame_offset persisted Static_talk);
  Sys.remove cal_path

(* A run timed at a location saves the miss and the offset there, and leaves
   the sequence's console-wide ones alone. *)
let test_located_miss () =
  let cal_path = Filename.temp_file "gp_scores_loc_" ".json" in
  Sys.remove cal_path;
  let logs = ref [] in
  let location = "victory_road_2f" in
  let _cal, est =
    calibrate ~location ~logs ~cal_path RC.empty (miss_obs ~with_stats:true ())
  in
  let est = Option.get est in
  let persisted =
    Option.get
      (Result.get_ok
         (R.Switch_rng_calibration.load_console ~path:cal_path
            ~console_id:"console-b" ()))
  in
  let module C = R.Switch_rng_calibration in
  check_eq ~show:string_of_int "one miss at the location" 1
    (List.length (C.miss_history ~location ~now_s:0.0 persisted Static_talk));
  check_eq ~show:string_of_int "none console-wide" 0
    (List.length (C.miss_history ~now_s:0.0 persisted Static_talk));
  check_eq ~show:string_of_int "the location's in-game offset" est.ingame_offset
    (C.ingame_offset ~location persisted Static_talk);
  check_eq ~show:string_of_bool "no console-wide in-game offset" true
    (persisted.ingame_offsets = []);
  Sys.remove cal_path

(* A target a miss said to avoid is saved at the run's location; the next run,
   loading the file, starts by avoiding it; a run with no location saves none. *)
let test_persisted_exclusion () =
  let cal_path = Filename.temp_file "gp_scores_excl_" ".json" in
  Sys.remove cal_path;
  let persistence ?location saved_entry : Rng_miss_calibration.persistence =
    {
      path = Some cal_path;
      console_id = "console-b";
      press_sequence = Wild;
      location;
      saved_entry;
      now_s = 1_765_400_000.0;
    }
  in
  let location = "victory_road_2f" in
  let log _ = () in
  Rng_miss_calibration.persist_exclusion ~log ~label:"Wild RNG"
    (Some (persistence ~location None))
    (0x1234, 500);
  Rng_miss_calibration.persist_exclusion ~log ~label:"Wild RNG"
    (Some (persistence None))
    (0x5678, 900);
  let saved =
    Result.get_ok
      (R.Switch_rng_calibration.load_console ~path:cal_path
         ~console_id:"console-b" ())
  in
  check_eq ~show:string_of_int "the next run avoids it" 1
    (List.length
       (Rng_miss_calibration.saved_exclusions
          (Some (persistence ~location saved))));
  check_eq ~show:string_of_int "another location does not" 0
    (List.length
       (Rng_miss_calibration.saved_exclusions
          (Some (persistence ~location:"route_10" saved))));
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

let scored cal = List.length (R.Rng_offset_scores.misses (RC.scores cal))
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
  check_eq ~show:string_of_int "one state scored" 1
    (List.length (List.hd (R.Rng_offset_scores.misses (RC.scores cal))))

(* A forced decision on states of several advances, with no earlier miss: the
   fork's tie, held as uncertain, nothing scored. *)
let check_held name cal est =
  check_eq ~show:string_of_bool (name ^ ": offsets kept") true (est = None);
  check_eq ~show:string_of_int (name ^ ": held") 1 (RC.uncertain_count cal);
  check_eq ~show:string_of_int (name ^ ": scored") 0 (scored cal)

(* Readings that never tell the states apart: the last candy forces the
   decision. *)
let test_last_candy_forces () =
  let used = ref 0 in
  let steps =
    fake_game_steps ~used (fun n ->
        Some (miss_obs ~level:(50 + n) ~with_stats:false ()))
  in
  let cal, est = refine ~max_rare_candies:2 steps ambiguous in
  check_eq ~show:string_of_int "candies used" 2 !used;
  check_held "last candy" cal est

let test_failed_candy_forces () =
  let used = ref 0 in
  let steps = fake_game_steps ~ok:false ~used (fun _ -> None) in
  let cal, est = refine steps ambiguous in
  check_eq ~show:string_of_int "candies used" 0 !used;
  check_held "failed candy" cal est

let test_unread_summary_forces () =
  let used = ref 0 in
  let cal, est = refine (fake_game_steps ~used (fun _ -> None)) ambiguous in
  check_eq ~show:string_of_int "candies used" 1 !used;
  check_held "unread summary" cal est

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

(* Console B, gate11 attempt 2: Gentle Raikou at Lv 50 and after each candy.
   Lv 51 leaves 8 states that show the same stats through Lv 60. *)
let gentle_stats =
  [|
    (161, 93, 72, 120, 115, 120); (164, 94, 72, 122, 117, 122);
    (167, 96, 74, 124, 119, 124); (170, 98, 75, 126, 122, 126);
    (173, 100, 77, 129, 124, 129); (176, 101, 78, 131, 126, 131);
    (179, 103, 80, 133, 128, 133); (182, 105, 81, 136, 130, 136);
    (185, 107, 82, 138, 133, 138); (188, 108, 83, 140, 135, 140);
    (191, 110, 85, 143, 137, 143);
  |]
[@@ocamlformat "disable"]

let gentle level : R.Rng_miss_search.observation =
  let hp, atk, def, spa, spd, spe = gentle_stats.(level - 50) in
  {
    nature = R.Base_stats.nature_of_name "Gentle";
    gender = Genderless;
    level;
    stats = Some { hp; atk; def; spa; spd; spe };
  }

let test_no_separating_level_stops () =
  let used = ref 0 in
  let steps = fake_game_steps ~used (fun n -> Some (gentle (50 + n))) in
  let steps =
    {
      steps with
      read_miss =
        (fun ~slot ->
          Option.map
            (fun (m : Rng_miss_calibration.summary_miss) ->
              { m with species = Some "raikou" })
            (steps.read_miss ~slot));
    }
  in
  let cal, est =
    Rng_candy_refinement.calibrate ~log:ignore ~label:"Static RNG"
      ~species:"raikou" ~encounter:Roamer
      ~target:
        {
          seeds = plan.seeds;
          seed_shift = 0;
          seed = 0x5FD4;
          delay_ms = 30603;
          advance = 3602;
        }
      ~candies:{ max_rare_candies = 10; steps; slot = 2 }
      (Rng_miss_calibration.rolling ~calibrator:RC.empty ~used_boot_offset_ms:0
         ~used_ingame_offset:0 ~used_csf_offset:0.0)
      (gentle 50)
  in
  check_eq ~show:string_of_int "one candy, not ten" 1 !used;
  check_held "raikou's 8 states" cal est

(* The wild path (Wild_rng_steps.calibrate_wild_miss's refinement): an Ekans
   plan on Route 10 misses one seed row and 15 advances late onto another
   Pokémon, read without stats; one candy's reading with stats determines it,
   and the loop stops. *)
let wild_plan =
  Result.get_ok
    (Wild_rng_plan.decode
       (obj
          {|{"species": "ekans", "location": "route_10", "tid": 12345,
             "sid": 54321, "frame_model": "switch"}|}))

let wild_miss () =
  let tgt = Result.get_ok (Wild_rng_plan.target wild_plan) in
  let slots = Result.get_ok (Wild_rng_plan.slots wild_plan) in
  let delays, seeds =
    Result.get_ok
      (Wild_rng_plan.seed_column_of ~seeds:wild_plan.seeds
         ~seed_shift:wild_plan.seed_shift)
  in
  let idx =
    Option.get
      (R.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:tgt.seed
         ~table_delay_ms:tgt.table_delay_ms)
  in
  let st =
    R.Rng_state.of_seed
      ~seed:seeds.(idx + 1)
      ~advance:(tgt.advance + 15) Method1
  in
  (tgt, slots, R.Wild_encounter.pokemon_of_state st slots ~super_rod:false)

let wild_obs (enc : R.Wild_encounter.result) ~levels ~with_stats :
    R.Rng_miss_search.observation =
  let db = Result.get_ok (R.Base_stats.load ()) in
  let bs = Option.get (R.Base_stats.find db enc.species) in
  let level = enc.level + levels in
  {
    nature = Some enc.pokemon.nature;
    gender = Unknown;
    level;
    stats =
      (if with_stats then
         Some
           (R.Base_stats.compute_stats ~base:bs.base ~nature:enc.pokemon.nature
              ~ivs:enc.pokemon.ivs ~level)
       else None);
  }

let test_wild_candy_stops_when_determined () =
  let tgt, slots, enc = wild_miss () in
  let used = ref 0 in
  let steps =
    fake_game_steps ~used (fun n ->
        Some (wild_obs enc ~levels:n ~with_stats:true))
  in
  let _, est =
    Rng_candy_refinement.calibrate ~log:ignore ~label:"Wild RNG"
      ~species:enc.species
      ~encounter:(Wild { slots; super_rod = false })
      ~target:
        {
          seeds = wild_plan.seeds;
          seed_shift = wild_plan.seed_shift;
          seed = tgt.seed;
          delay_ms = tgt.table_delay_ms;
          advance = tgt.advance;
        }
      ~candies:{ max_rare_candies = 5; steps; slot = 2 }
      (Rng_miss_calibration.rolling ~calibrator:RC.empty ~used_boot_offset_ms:0
         ~used_ingame_offset:0 ~used_csf_offset:0.0)
      (wild_obs enc ~levels:0 ~with_stats:false)
  in
  check_eq ~show:string_of_int "wild: one candy" 1 !used;
  check_eq ~show:string_of_int "wild: in-game offset from the 15 late" (-15)
    (Option.fold ~none:0 ~some:(fun (e : RC.estimate) -> e.ingame_offset) est)

let () =
  test_ambiguous_then_exact ();
  test_located_miss ();
  test_persisted_exclusion ();
  test_wild_candy_stops_when_determined ();
  test_no_separating_level_stops ();
  test_candy_decides ();
  test_last_candy_forces ();
  test_failed_candy_forces ();
  test_unread_summary_forces ();
  test_determined_uses_none ();
  print_endline "test_rng_miss_scores: ok"

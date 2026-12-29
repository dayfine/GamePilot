(* Tests for the static_rng game action: plan decoding, Method 1 target search,
   static encounter blind-press sequence, and attempt-loop decisions on fake
   game steps standing in for the hard reset, battle-intro visual shiny
   detector, catch runner, and party Summary shiny-star check. *)

open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let command_text = function
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let test_decode () =
  let p1 =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj
            {|{"species": "zapdos", "ball": "ultra-ball", "balls": 25,
               "attempts": 5, "boot_offset_ms": -30, "seed_shift": 8,
               "ingame_offset": -2, "advances": [1000, 3500],
               "catch_mode": "phase1", "visual_shiny_check": true,
               "frame_model": "switch"}|}))
  in
  check_eq ~show:Fun.id "species" "zapdos" p1.species;
  check_eq ~show:string_of_int "tid" 12345 p1.tid;
  check_eq ~show:string_of_int "sid" 54321 p1.sid;
  check_eq ~show:string_of_int "boot_offset_ms" (-30) p1.boot_offset_ms;
  check_eq ~show:string_of_int "seed_shift" 8 p1.seed_shift;
  check_eq ~show:string_of_int "ingame_offset" (-2) p1.ingame_offset;
  check_eq ~show:string_of_int "min_advance" 1000 p1.min_advance;
  check_eq ~show:string_of_int "max_advance" 3500 p1.max_advance;
  check_eq ~show:string_of_int "attempts" 5 p1.attempts;
  check_eq ~show:Fun.id "ball" "ultra-ball" p1.capture.ball;
  check_eq ~show:string_of_int "balls" 25 p1.capture.max_balls;
  check_eq ~show:string_of_bool "visual_shiny_check" true p1.visual_shiny_check;
  check_eq ~show:Fun.id "frame_model" "switch" p1.frame_model;
  (match p1.catch_mode with
  | Wild_rng_plan.Catch_policy { policy; _ } ->
      check_eq ~show:Fun.id "policy ball" "ultra-ball" policy.ball_name;
      check_eq ~show:string_of_bool "phase1 has no wall" false
        (Option.is_some policy.wall)
  | Wild_rng_plan.Throw_only -> failwith "expected Catch_policy");
  let cal : Frlg_rng.Switch_rng_calibration.entry =
    {
      boot_offset_ms = -20;
      seed_shift = 4;
      ingame_offsets =
        [ (Wild, -22); (Static_talk, 3); (Static_poke_flute, 40) ];
      csf_offsets = [];
      miss_history = [];
      landing_parities = [];
      locations = [];
      egg_histories = [];
      updated_at = "2026-11-27T00:00:00Z";
    }
  in
  let p1_cal = Static_rng.apply_calibration cal p1 in
  check_eq ~show:string_of_int "calibrated boot_offset_ms" (-50)
    p1_cal.boot_offset_ms;
  check_eq ~show:string_of_int "calibrated seed_shift" 12 p1_cal.seed_shift;
  check_eq ~show:string_of_int "talk takes static_talk's ingame_offset" 1
    p1_cal.ingame_offset;
  let flute_cal =
    Static_rng.apply_calibration cal { p1 with trigger = Poke_flute }
  in
  check_eq ~show:string_of_int "poke_flute takes static_poke_flute's" 38
    flute_cal.ingame_offset;
  let wild_only = { cal with ingame_offsets = [ (Wild, -22) ] } in
  check_eq ~show:string_of_int "no static_talk offset: plan's own kept" (-2)
    (Static_rng.apply_calibration wild_only p1).ingame_offset;
  let p_default =
    Result.get_ok
      (Static_rng.decode ~fallback ~default_frame_model:"switch"
         (obj {|{"species": "articuno"}|}))
  in
  check_eq ~show:Fun.id "default frame_model from backend" "switch"
    p_default.frame_model;
  check_eq ~show:string_of_bool "default visual_shiny_check on the switch" true
    p_default.visual_shiny_check;
  check_eq ~show:string_of_int "default attempts" 25 p_default.attempts;
  (match
     Static_rng.decode ~fallback
       (obj {|{"species": "zapdos", "catch_mode": "invalid"}|})
   with
  | Ok _ -> failwith "expected invalid catch_mode to fail"
  | Error c ->
      check_eq ~show:Fun.id "invalid catch_mode"
        "bad_args: static_rng: catch_mode is invalid, not throw_only, phase1, \
         phase2, or spore_ball"
        (Pokemon_engine.Failure.cause_to_string c));
  match
    Static_rng.decode ~fallback
      (obj {|{"species": "zapdos", "boot_offset_ms": 20000}|})
  with
  | Ok _ -> failwith "expected out-of-range boot_offset_ms to fail"
  | Error c ->
      check_eq ~show:Fun.id "out-of-range boot_offset_ms"
        "bad_args: static_rng: boot_offset_ms is 20000, not -10000..10000"
        (Pokemon_engine.Failure.cause_to_string c)

let test_target_and_presses () =
  let plan =
    Result.get_ok (Static_rng.decode ~fallback (obj {|{"species": "zapdos"}|}))
  in
  let target = Result.get_ok (Static_rng.target plan) in
  let shiny =
    Frlg_rng.Pokemon_generation.shiny_type_of_pid target.pokemon.pid
      ~tid_xor_sid:(plan.tid lxor plan.sid)
  in
  check_eq ~show:string_of_bool "target PID is shiny" true (shiny <> Normal);
  let cmds =
    Static_encounter_presses.blind_presses ~trigger:Talk
      {
        seed_delay_ms = 33033;
        csf_delay_ms = 3348;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 12625;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id "static encounter blind presses"
    "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, Start 200/300, wait \
     7625, B 200/300, A 200/800, A 80/240, A 80/240, A 80/240"
    cmds

let test_poke_flute_trigger () =
  let plan =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj
            {|{"species": "snorlax", "trigger": "poke_flute",
               "frame_model": "switch", "advances": [1000, 6000]}|}))
  in
  check_eq ~show:string_of_bool "decoded poke_flute" true
    (plan.trigger = Poke_flute);
  check_eq ~show:string_of_bool "default trigger is talk" true
    ((Result.get_ok
        (Static_rng.decode ~fallback (obj {|{"species": "zapdos"}|})))
       .trigger = Talk);
  (match
     Static_rng.decode ~fallback
       (obj {|{"species": "snorlax", "trigger": "whistle"}|})
   with
  | Ok _ -> failwith "expected an unknown trigger to fail"
  | Error c ->
      check_eq ~show:Fun.id "unknown trigger"
        "bad_args: static_rng: trigger is whistle, not talk, poke_flute, \
         walk_up or talk_then_a"
        (Pokemon_engine.Failure.cause_to_string c));
  let target = Result.get_ok (Static_rng.target plan) in
  check_eq ~show:string_of_bool "Snorlax target waits at least 16000 ms" true
    (target.timings.ingame_delay_ms >= 16000);
  let cmds =
    Static_encounter_presses.blind_presses ~trigger:Poke_flute
      {
        seed_delay_ms = 50075;
        csf_delay_ms = 3333;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 20500;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id "Poke Flute Snorlax blind presses"
    "wait 50075, A 3000/0, wait 333, A 50/1450, B 50/2450, A 200/1300, A \
     200/9800, A 200/4800, A 200/200"
    cmds

(* Mewtwo: no Start menu hold, the talk, the in-game wait less 4200 ms, the A
   that starts the battle; a plan names the trigger, a target option picks it. *)
let test_mewtwo_trigger () =
  let decoded json = Result.get_ok (Static_rng.decode ~fallback (obj json)) in
  let named = decoded {|{"species": "mewtwo", "trigger": "talk_then_a"}|} in
  let picked = decoded {|{"species": "mewtwo", "species_option": "target"}|} in
  check_eq ~show:string_of_bool "the trigger a plan names" true
    (named.trigger = Talk_then_a);
  check_eq ~show:string_of_bool "the trigger the target option picks" true
    (picked.trigger = Talk_then_a);
  let cmds =
    Static_encounter_presses.blind_presses ~trigger:Talk_then_a
      {
        seed_delay_ms = 50075;
        csf_delay_ms = 3333;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 20500;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id "Mewtwo blind presses"
    "wait 50075, A 3000/0, wait 333, A 50/1450, B 50/2450, A 200/16300, A \
     200/200"
    cmds

(* Ho-Oh: no Start menu hold, the in-game wait less 4000 ms, a step up. *)
let test_walk_up_trigger () =
  let plan =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj {|{"species": "ho-oh", "trigger": "walk_up"}|}))
  in
  check_eq ~show:string_of_bool "decoded walk_up" true (plan.trigger = Walk_up);
  let cmds =
    Static_encounter_presses.blind_presses ~trigger:Walk_up
      {
        seed_delay_ms = 50075;
        csf_delay_ms = 3333;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 20500;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id "Ho-Oh blind presses"
    "wait 50075, A 3000/0, wait 333, A 50/1450, B 50/2450, wait 16500, Up \
     800/700"
    cmds

let caught_summary : Pokemon_catch.Catch_runner.summary =
  { turns = 5; balls_thrown = 3; switches = 1; heals = 0 }

let reading_of verdict : Frlg_readers.Shiny_encounter_reader.reading =
  { verdict; wild_intro_ms = Some 3800.; phase = Intro_complete }

let zapdos_capture =
  (Result.get_ok (Static_rng.decode ~fallback (obj {|{"species": "zapdos"}|})))
    .capture

let run_policy_case ~verdicts ~catch_outcome ~shiny_on ~attempts ~party =
  let find_n = ref 0 in
  let miss_n = ref 0 in
  let catch_n = ref 0 in
  let summary_slots = ref [] in
  let hand_overs = ref 0 in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          incr find_n;
          true);
      detect_shiny =
        Some
          (fun () ->
            let idx = min (!find_n - 1) (Array.length verdicts - 1) in
            reading_of verdicts.(idx));
      on_miss =
        (fun ~party:_ ->
          incr miss_n;
          None);
      leave_shiny = Fun.const None;
      catch_battle =
        (fun ~shiny:_ ->
          incr catch_n;
          catch_outcome);
      finish_catch = (fun _ -> true);
      hand_over = (fun _ -> incr hand_overs);
    }
  in
  let steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "legacy catch should not run");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at =
        (fun slot ->
          summary_slots := slot :: !summary_slots;
          if !find_n = shiny_on then Star "snorlax" else No_star None);
      log = ignore;
      show_counters = ignore;
    }
  in
  let r = Static_rng.run steps ~attempts zapdos_capture ~party in
  (r, !find_n, !miss_n, !catch_n, List.rev !summary_slots)

let test_visual_shiny_and_reset_loop () =
  let open Frlg_readers.Shiny_encounter_reader in
  (* Shiny hit on attempt 1 -> catch -> summary slot 6 confirmed. *)
  let r1, finds1, misses1, catches1, slots1 =
    run_policy_case ~verdicts:[| Shiny |] ~catch_outcome:(Caught caught_summary)
      ~shiny_on:1 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "shiny hit on attempt 1" None
    (Static_rng.failure_code r1.end_);
  check_eq ~show:string_of_int "hit attempt count" 1 r1.attempts;
  check_eq ~show:string_of_int "hit finds" 1 finds1;
  check_eq ~show:string_of_int "hit misses" 0 misses1;
  check_eq ~show:string_of_int "hit catches" 1 catches1;
  check_eq
    ~show:(fun xs -> String.concat "," (List.map string_of_int xs))
    "hit summary slot" [ 6 ] slots1;

  (* Visual miss on attempt 1 skips catch and resets; shiny hit on attempt 2. *)
  let r2, finds2, misses2, catches2, slots2 =
    run_policy_case ~verdicts:[| Not_shiny; Shiny |]
      ~catch_outcome:(Caught caught_summary) ~shiny_on:2 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "visual miss then shiny hit" None
    (Static_rng.failure_code r2.end_);
  check_eq ~show:string_of_int "miss+hit attempt count" 2 r2.attempts;
  check_eq ~show:string_of_int "miss+hit finds" 2 finds2;
  check_eq ~show:string_of_int "miss+hit misses" 1 misses2;
  check_eq ~show:string_of_int "miss+hit catches" 1 catches2;
  check_eq
    ~show:(fun xs -> String.concat "," (List.map string_of_int xs))
    "miss+hit summary slot" [ 6 ] slots2;

  (* All attempts visually miss -> static_rng_not_shiny_intro, 0 catches. *)
  let r3, finds3, misses3, catches3, slots3 =
    run_policy_case ~verdicts:[| Not_shiny |]
      ~catch_outcome:(Caught caught_summary) ~shiny_on:99 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "all visual misses" (Some "static_rng_not_shiny_intro")
    (Static_rng.failure_code r3.end_);
  check_eq ~show:string_of_int "all misses attempts" 3 r3.attempts;
  check_eq ~show:string_of_int "all misses finds" 3 finds3;
  check_eq ~show:string_of_int "all misses on_miss count" 3 misses3;
  check_eq ~show:string_of_int "all misses catches" 0 catches3;
  check_eq ~show:string_of_int "all misses summary checks" 0
    (List.length slots3);

  (* A shiny's catch that pauses is left for a person: no other attempt. *)
  let r4, finds4, _, catches4, _ =
    run_policy_case ~verdicts:[| Shiny |]
      ~catch_outcome:
        (Paused { reason = "max turns reached"; summary = caught_summary })
      ~shiny_on:1 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "a shiny's catch pause is not reset away" (Some "needs_takeover")
    (Static_rng.failure_code r4.end_);
  check_eq ~show:string_of_int "pause finds" 1 finds4;
  check_eq ~show:string_of_int "pause catches" 1 catches4;

  (* Party full fails before the first reset. *)
  let r5, finds5, _, catches5, _ =
    run_policy_case ~verdicts:[| Shiny |] ~catch_outcome:(Caught caught_summary)
      ~shiny_on:1 ~attempts:3 ~party:6
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "party full" (Some "static_rng_party_full")
    (Static_rng.failure_code r5.end_);
  check_eq ~show:string_of_int "party full attempts" 0 r5.attempts;
  check_eq ~show:string_of_int "party full finds" 0 finds5;
  check_eq ~show:string_of_int "party full catches" 0 catches5

let test_legacy_retry_loop () =
  let n = ref 0 in
  let capture_ok : Capture.result =
    {
      end_ = All_caught;
      encounters = 1;
      balls_thrown = 2;
      caught = [ { species = Some "zapdos"; destination = Party } ];
    }
  in
  let steps : Wild_rng.game_steps =
    {
      catch =
        (fun _ ~party:_ ->
          incr n;
          capture_ok);
      policy_catch = None;
      keep_plain = false;
      summary_at = (fun _ -> if !n = 2 then Star "snorlax" else No_star None);
      log = ignore;
      show_counters = ignore;
    }
  in
  let r = Static_rng.run steps ~attempts:3 zapdos_capture ~party:5 in
  check_eq
    ~show:(Option.value ~default:"ok")
    "legacy retry hits on attempt 2" None
    (Static_rng.failure_code r.end_);
  check_eq ~show:string_of_int "legacy attempts" 2 r.attempts

(* Moltres, 2026-12-09: the plan's status_move picks Stun Spore (move 2)
   for the sleeper (5 is no move slot), and wall_slot a tank. *)
let test_status_move () =
  let decode json = Static_rng.decode ~fallback (obj json) in
  let status_move json =
    match (Result.get_ok (decode json)).catch_mode with
    | Wild_rng_plan.Catch_policy { policy; _ } ->
        Option.map
          (fun (r : Pokemon_catch.Catch_state.role_config) -> r.move_slot)
          policy.status_setter
    | Wild_rng_plan.Throw_only -> None
  in
  let show = function Some m -> string_of_int m | None -> "none" in
  check_eq ~show "phase1 default: Spore" (Some 1)
    (status_move {|{"species": "moltres", "catch_mode": "phase1"}|});
  check_eq ~show "phase1 status_move" (Some 2)
    (status_move
       {|{"species": "moltres", "catch_mode": "phase1", "status_move": 2}|});
  check_eq ~show "phase2 status_move" (Some 3)
    (status_move
       {|{"species": "moltres", "catch_mode": "phase2", "status_move": 3}|});
  let wall json =
    match (Result.get_ok (decode json)).catch_mode with
    | Wild_rng_plan.Catch_policy { policy; _ } ->
        ( Option.map
            (fun (w : Pokemon_catch.Catch_state.wall_config) -> w.slot)
            policy.wall,
          policy.send_in_order )
    | Wild_rng_plan.Throw_only -> (None, [])
  in
  let show_wall (w, order) =
    show w ^ " / " ^ String.concat "," (List.map string_of_int order)
  in
  check_eq ~show:show_wall "phase1 default: no wall"
    (None, [ 1; 2; 3; 4; 5 ])
    (wall {|{"species": "moltres", "catch_mode": "phase1"}|});
  check_eq ~show:show_wall "Blastoise (4) walls and comes in first"
    (Some 4, [ 4; 1; 2; 3; 5 ])
    (wall {|{"species": "moltres", "catch_mode": "phase1", "wall_slot": 4}|});
  check_eq ~show:string_of_bool "status_move 5 refused" true
    (Result.is_error
       (decode
          {|{"species": "moltres", "catch_mode": "phase1", "status_move": 5}|}))

let test_cal_ball_row_and_exclude_targets () =
  let p =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj
            {|{"species": "zapdos", "frame_model": "switch",
               "catch_mode": "spore_ball", "cal_ball_row": 1}|}))
  in
  let row = Option.fold ~none:"the plan's ball" ~some:string_of_int in
  check_eq ~show:row "cal_ball_row" (Some 1) p.cal_ball_row;
  check_eq ~show:string_of_bool "switch policy defaults visual_shiny_check" true
    p.visual_shiny_check;
  check_eq ~show:Fun.id "switch default seeds" "rng_seeds_switch_fr_eng.json"
    p.seeds;
  let first = Result.get_ok (Static_rng.target p) in
  let next =
    Result.get_ok
      (Static_rng.target ~exclude_targets:[ (first.seed, first.advance) ] p)
  in
  check_eq ~show:string_of_bool "exclude_targets skips first static target" true
    (next.seed <> first.seed || next.advance <> first.advance);
  let shiny =
    Frlg_rng.Pokemon_generation.shiny_type_of_pid next.pokemon.pid
      ~tid_xor_sid:(p.tid lxor p.sid)
  in
  check_eq ~show:string_of_bool "fallback static target is shiny" true
    (shiny <> Normal)

let switch_zapdos extra =
  Result.get_ok
    (Static_rng.decode ~fallback
       (obj
          (Printf.sprintf {|{"species": "zapdos", "frame_model": "switch"%s}|}
             extra)))

(* Whether a miss's catch is worked out with chips; the catch itself needs a
   console and stops at its first read. *)
let miss_is_chipped extra =
  let chipper =
    {|, "chipper": {"species": "charizard", "level": 85, "moves": ["dragon-rage"]}, "wall_slot": 1, "catch_mode": "throw_only"|}
  in
  let plan = switch_zapdos (chipper ^ extra) in
  let lines = ref [] in
  let steps =
    Static_rng.live_calibrated_game_steps
      ~log:(fun l -> lines := l :: !lines)
      plan
      (Result.get_ok (Static_rng.target plan))
  in
  let catch = Option.get steps.policy_catch in
  (try ignore (catch.on_miss ~party:1 : Wild_rng.miss_catch option)
   with Effect.Unhandled _ -> ());
  List.exists (fun l -> Strings.Contains.substring l "chip plan") !lines

let test_chip_misses () =
  check_eq ~show:string_of_bool "a miss is chipped by default" true
    (miss_is_chipped "");
  check_eq ~show:string_of_bool "chip_misses false: thrown at from the start"
    false
    (miss_is_chipped {|, "chip_misses": false|})

(* With ["catch_misses": false] a miss ends at once: no catch is started (its
   reads and presses would need a console here) and the aim is another target. *)
let test_misses_left_uncaught () =
  check_eq ~show:string_of_bool "misses are caught by default" true
    (switch_zapdos "").catch_misses;
  let plan = switch_zapdos {|, "catch_misses": false|} in
  let first = Result.get_ok (Static_rng.target plan) in
  let lines = ref [] in
  let steps =
    Static_rng.live_calibrated_game_steps
      ~log:(fun l -> lines := l :: !lines)
      plan first
  in
  ignore
    ((Option.get steps.policy_catch).on_miss ~party:1
      : Wild_rng.miss_catch option);
  let logged text =
    List.exists (fun l -> Strings.Contains.substring l text) !lines
  in
  check_eq ~show:string_of_bool "the miss is left uncaught" true
    (logged "visual miss left uncaught");
  check_eq ~show:string_of_bool "the next attempt aims at another target" true
    (logged
       (Printf.sprintf "next, a target other than %04X / %d." first.seed
          first.advance));
  check_eq ~show:Fun.id "refused without the visual check"
    "bad_args: static_rng: catch_misses false needs visual_shiny_check"
    (match
       Static_rng.decode ~fallback
         (obj
            {|{"species": "zapdos", "frame_model": "switch",
               "visual_shiny_check": false, "catch_misses": false}|})
     with
    | Ok _ -> "decoded"
    | Error c -> Pokemon_engine.Failure.cause_to_string c)

let test_method1_rolling_miss_calibration () =
  let plan =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj {|{"species": "zapdos", "frame_model": "switch"}|}))
  in
  let tgt = Result.get_ok (Static_rng.target plan) in
  let delays, seeds =
    Result.get_ok
      (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
         ~seed_shift:plan.seed_shift)
  in
  let idx =
    Option.get
      (Frlg_rng.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:tgt.seed
         ~table_delay_ms:tgt.table_delay_ms)
  in
  let miss_idx = idx + 1 in
  let miss_adv = tgt.advance + 15 in
  let gen =
    Frlg_rng.Pokemon_generation.pokemon_of_state
      (Frlg_rng.Rng_state.of_seed ~seed:seeds.(miss_idx) ~advance:miss_adv
         Method1)
  in
  let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
  let zapdos = Option.get (Frlg_rng.Base_stats.find db "zapdos") in
  let stats =
    Frlg_rng.Base_stats.compute_stats ~base:zapdos.base ~nature:gen.nature
      ~ivs:gen.ivs ~level:50
  in
  let obs : Frlg_rng.Rng_miss_search.observation =
    {
      nature = Some gen.nature;
      gender = Genderless;
      level = 50;
      stats = Some stats;
    }
  in
  let cal_path = Filename.temp_file "gp_static_cal_" ".json" in
  Sys.remove cal_path;
  let logs = ref [] in
  let res =
    Rng_miss_calibration.report_and_calibrate
      ~log:(fun s -> logs := s :: !logs)
      ~label:"Static RNG (attempt 1/5)" ~species:plan.species ~encounter:Method1
      ~target:
        {
          seeds = plan.seeds;
          seed_shift = plan.seed_shift;
          seed = tgt.seed;
          delay_ms = tgt.table_delay_ms;
          advance = tgt.advance;
        }
      ~persistence:
        (Rng_miss_calibration.persistence ~path:cal_path ~console_id:"console-b"
           ~press_sequence:Static_talk ~now_s:0.0 ())
      (Rng_miss_calibration.rolling
         ~calibrator:Frlg_rng.Rolling_calibrator.empty ~used_boot_offset_ms:0
         ~used_ingame_offset:0 ~used_csf_offset:0.0)
      obs
  in
  let est = Option.get (snd res) in
  let expected_boot = -(delays.(miss_idx) - tgt.table_delay_ms) in
  check_eq ~show:string_of_int "rolling sample_count" 1 est.sample_count;
  check_eq ~show:string_of_int "rolling boot_offset_ms" expected_boot
    est.boot_offset_ms;
  check_eq ~show:string_of_int "rolling ingame_offset" (-15) est.ingame_offset;
  let persisted =
    Option.get
      (Result.get_ok
         (Frlg_rng.Switch_rng_calibration.load_console ~path:cal_path
            ~console_id:"console-b" ()))
  in
  check_eq
    ~show:(fun o -> if o = None then "None" else "Some _")
    "another console's entry untouched" None
    (Result.get_ok
       (Frlg_rng.Switch_rng_calibration.load_console ~path:cal_path
          ~console_id:"console-a" ()));
  check_eq ~show:string_of_int "persisted boot_offset_ms" expected_boot
    persisted.boot_offset_ms;
  check_eq ~show:string_of_int "persisted static_talk ingame_offset" (-15)
    (Frlg_rng.Switch_rng_calibration.ingame_offset persisted Static_talk);
  check_eq ~show:string_of_int "only static_talk's offset persisted" 1
    (List.length persisted.ingame_offsets);
  if Sys.file_exists cal_path then Sys.remove cal_path

let test_watch_counters_and_attempt_logging () =
  let emitted = ref [] in
  let find_n = ref 0 in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          incr find_n;
          true);
      detect_shiny =
        Some
          (fun () ->
            if !find_n = 1 then reading_of Not_shiny else reading_of Shiny);
      on_miss = (fun ~party:_ -> None);
      leave_shiny = Fun.const None;
      catch_battle = (fun ~shiny:_ -> Caught caught_summary);
      finish_catch = (fun _ -> true);
      hand_over = (fun _ -> failwith "no takeover expected");
    }
  in
  let steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "unused");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at = (fun _ -> Star "snorlax");
      log = ignore;
      show_counters = (fun items -> emitted := items :: !emitted);
    }
  in
  let r = Static_rng.run steps ~attempts:3 zapdos_capture ~party:5 in
  check_eq
    ~show:(Option.value ~default:"ok")
    "counter test shiny" None
    (Static_rng.failure_code r.end_);
  let formatted =
    !emitted |> List.rev
    |> List.map (fun items ->
           items
           |> List.map (fun (c : Wire.Watch.counter) ->
                  Printf.sprintf "%s=%s" c.label c.value)
           |> String.concat " ")
    |> String.concat " -> "
  in
  check_eq ~show:Fun.id "static_rng watch counters"
    "attempt=1/3 phase=reset -> attempt=1/3 phase=encounter -> attempt=2/3 \
     phase=reset -> attempt=2/3 phase=encounter -> attempt=2/3 phase=catch -> \
     attempt=2/3 phase=summary -> attempt=2/3 phase=shiny"
    formatted

let test_park_shiny () =
  let finds = ref 0 and misses = ref 0 in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          incr finds;
          true);
      detect_shiny =
        Some (fun () -> reading_of (if !finds = 1 then Unknown else Shiny));
      on_miss =
        (fun ~party:_ ->
          incr misses;
          None);
      leave_shiny = Fun.const None;
      catch_battle = (fun ~shiny:_ -> failwith "parking used a battle input");
      finish_catch = (fun _ -> failwith "parking finished a catch");
      hand_over = (fun _ -> failwith "no takeover expected");
    }
  in
  let steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "parking started a catch");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at = (fun _ -> failwith "parking opened the summary");
      log = ignore;
      show_counters = ignore;
    }
  in
  let result = Shiny_park.run steps ~attempts:3 ~party:5 in
  check_eq ~show:string_of_bool "park on shiny" true (Result.is_ok result);
  check_eq ~show:string_of_int "one retry before parking" 2 !finds;
  check_eq ~show:string_of_int "unknown intro does not calibrate" 0 !misses

let test_poke_flute_advance_parity () =
  let plan =
    Result.get_ok
      (Static_rng.decode ~fallback
         (obj
            {|{"species": "snorlax", "trigger": "poke_flute",
               "frame_model": "switch"}|}))
  in
  let module LP = Frlg_rng.Landing_parity in
  let module Cal = Frlg_rng.Switch_rng_calibration in
  let odd = Result.get_ok (Static_rng.target ~advance_parity:Odd plan) in
  let even = Result.get_ok (Static_rng.target ~advance_parity:Even plan) in
  check_eq ~show:string_of_int "odd Snorlax target is odd" 1 (odd.advance land 1);
  check_eq ~show:string_of_int "even Snorlax target is even" 0
    (even.advance land 1);
  let cal_path = Filename.temp_file "gp_snorlax_parity_" ".json" in
  Sys.remove cal_path;
  let seq = Static_rng.press_sequence plan.trigger in
  ignore
    (Result.get_ok
       (Cal.record_landing ~path:cal_path ~console_id:"switch-test" seq
          ~aimed:2016 ~landed:2015));
  ignore
    (Result.get_ok
       (Cal.record_landing ~path:cal_path ~console_id:"switch-test" seq
          ~aimed:2164 ~landed:2165));
  let persistence =
    Rng_miss_calibration.persistence ~path:cal_path ~console_id:"switch-test"
      ~press_sequence:seq ~now_s:1700000000.0 ()
  in
  let locked = Rng_miss_calibration.locked_parity (Some persistence) in
  check_eq
    ~show:(function
      | None -> "none" | Some LP.Even -> "even" | Some Odd -> "odd")
    "two off-aim odd landings lock Poke_flute to Odd" (Some LP.Odd) locked;
  let chosen = Result.get_ok (Static_rng.target ?advance_parity:locked plan) in
  check_eq ~show:string_of_int "locked Poke_flute target matches odd parity" 1
    (chosen.advance land 1);
  if Sys.file_exists cal_path then Sys.remove cal_path

let () =
  test_decode ();
  test_target_and_presses ();
  test_poke_flute_trigger ();
  test_poke_flute_advance_parity ();
  test_walk_up_trigger ();
  test_mewtwo_trigger ();
  test_visual_shiny_and_reset_loop ();
  test_park_shiny ();
  test_legacy_retry_loop ();
  test_cal_ball_row_and_exclude_targets ();
  test_misses_left_uncaught ();
  test_chip_misses ();
  test_status_move ();
  test_method1_rolling_miss_calibration ();
  test_watch_counters_and_attempt_logging ();
  print_endline "static_rng: all passed"

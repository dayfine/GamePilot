(* Typed tests for gift_rng (Celadon Game Corner prize RNG) and surf action
   decoding. Fake game_steps stand in for live prize claims and Summary checks;
   switch_state and capture_first_submit stand in for a live Switch checkpoint
   session up to attempt 1's blind presses. *)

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

let test_decode () =
  let fallback : Wild_rng_plan.trainer_ids =
    { tid = Some 12345; sid = Some 54321 }
  in
  (match
     Gift_rng.decode ~fallback
       (obj {|{"species": "scyther", "prize_row": "3"}|})
   with
  | Ok p ->
      check_eq ~show:Fun.id "species" "scyther" p.species;
      check_eq ~show:string_of_int "prize_row from string" 3 p.prize_row;
      check_eq ~show:string_of_int "tid from fallback" 12345 p.tid;
      check_eq ~show:string_of_int "sid from fallback" 54321 p.sid;
      check_eq ~show:Fun.id "default frame_model" "mgba" p.frame_model;
      check_eq ~show:string_of_int "default attempts" 25 p.attempts
  | Error c ->
      failwith
        ("unexpected decode error: " ^ Pokemon_engine.Failure.cause_to_string c));
  (match
     Gift_rng.decode ~fallback
       (obj
          {|{"species": "scyther", "prize_row": 3, "frame_model": "switch",
             "attempts": 5}|})
   with
  | Ok p ->
      check_eq ~show:string_of_int "prize_row from int" 3 p.prize_row;
      check_eq ~show:Fun.id "switch frame_model" "switch" p.frame_model;
      check_eq ~show:string_of_int "attempts" 5 p.attempts;
      let cal : Frlg_rng.Switch_rng_calibration.entry =
        {
          boot_offset_ms = -33;
          seed_shift = 4;
          ingame_offsets = [ (Wild, -22); (Gift, -2) ];
          csf_offsets = [];
          miss_history = [];
          landing_parities = [];
          locations = [];
          egg_histories = [];
          updated_at = "2026-11-27T00:00:00Z";
        }
      in
      let p = Gift_rng.apply_calibration cal p in
      check_eq ~show:string_of_int "calibrated boot_offset_ms" (-33)
        p.boot_offset_ms;
      check_eq ~show:string_of_int "calibrated seed_shift" 4 p.seed_shift;
      check_eq ~show:string_of_int "calibrated ingame_offset" (-2)
        p.ingame_offset
  | Error c ->
      failwith
        ("unexpected decode error: " ^ Pokemon_engine.Failure.cause_to_string c));
  (match
     Gift_rng.decode ~fallback (obj {|{"species": "scyther", "prize_row": 9}|})
   with
  | Ok _ -> failwith "expected out-of-range prize_row to fail"
  | Error c ->
      check_eq ~show:Fun.id "out-of-range prize_row"
        "bad_args: gift_rng: prize_row is 9, not 0..4"
        (Pokemon_engine.Failure.cause_to_string c));
  match
    Gift_rng.decode ~fallback
      (obj {|{"species": "scyther", "prize_row": "abc"}|})
  with
  | Ok _ -> failwith "expected non-numeric prize_row to fail"
  | Error c ->
      check_eq ~show:Fun.id "non-numeric prize_row"
        "bad_args: gift_rng: prize_row is \"abc\", not a prize row (0-4)"
        (Pokemon_engine.Failure.cause_to_string c)

(* With no [prize_row], the species's row in the run's game. *)
let decoded_row options args =
  Gift_rng.decode_non_shiny ~options (obj args)
  |> Result.map (fun (_, _, row) -> row)

let row game species =
  let options =
    Result.get_ok
      (Run_options.check [ Census_ledger.game_declared ] [ ("game", game) ])
  in
  decoded_row options (Printf.sprintf {|{"species": %S}|} species)

(* The program's plan: Hitmonchan unless the [target] option names another. *)
let target_row game target =
  let options =
    Result.get_ok
      (Run_options.check
         [ Census_ledger.game_declared; Gift_targets.target_declared ]
         [ ("game", game); ("target", target) ])
  in
  decoded_row options {|{"species": "hitmonchan", "species_option": "target"}|}

let row_of_species =
  let open OUnit2 in
  let open Matchers in
  let row_is n = is_ok_and_holds (equal_to ~printer:string_of_int n) in
  "row_of_species"
  >::: [
         ( "Dratini on FireRed" >:: fun _ ->
           assert_that (row "firered" "dratini") (row_is 2) );
         ( "Dratini on LeafGreen" >:: fun _ ->
           assert_that (row "leafgreen" "dratini") (row_is 3) );
         ( "Pinsir on LeafGreen" >:: fun _ ->
           assert_that (row "leafgreen" "pinsir") (row_is 2) );
         ( "Pinsir on FireRed is no prize" >:: fun _ ->
           assert_that (row "firered" "pinsir")
             (is_error_and_holds
                (equal_to ~printer:Pokemon_engine.Failure.cause_to_string
                   (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
                      "gift_rng: pinsir is no Game Corner prize in firered")))
         );
         ( "target Dratini on FireRed" >:: fun _ ->
           assert_that (target_row "firered" "dratini") (row_is 2) );
         ( "target Dratini on LeafGreen" >:: fun _ ->
           assert_that (target_row "leafgreen" "dratini") (row_is 3) );
         ( "target Lapras reads no row" >:: fun _ ->
           assert_that (target_row "leafgreen" "lapras") (row_is 0) );
         ( "target Scyther on LeafGreen is no prize" >:: fun _ ->
           assert_that
             (target_row "leafgreen" "scyther")
             (is_error_and_holds
                (equal_to ~printer:Pokemon_engine.Failure.cause_to_string
                   (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
                      "gift_rng: scyther is no Game Corner prize in leafgreen")))
         );
       ]

let test_target_and_presses () =
  let fallback : Wild_rng_plan.trainer_ids =
    { tid = Some 12345; sid = Some 54321 }
  in
  let plan =
    Result.get_ok
      (Gift_rng.decode ~fallback
         (obj {|{"species": "scyther", "prize_row": "3"}|}))
  in
  let target = Result.get_ok (Gift_rng.target plan) in
  let shiny =
    Frlg_rng.Pokemon_generation.shiny_type_of_pid target.pokemon.pid
      ~tid_xor_sid:(plan.tid lxor plan.sid)
  in
  check_eq ~show:string_of_bool "target PID is shiny" true (shiny <> Normal);
  let cmds =
    Gift_rng.blind_presses ~prize_row:3
      {
        seed_delay_ms = 33033;
        csf_delay_ms = 3348;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 10000;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id
    "scyther row 3 blind presses: a wait under 2 s is all the claim's, no lead"
    "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, wait 0, A 200/1300, \
     A 200/1300, Down 100/300, Down 100/300, Down 100/300, wait 400, wait 400, \
     A 200/1800, A 200/2800"
    cmds;
  let long =
    Gift_rng.blind_presses ~prize_row:2
      {
        seed_delay_ms = 33033;
        csf_delay_ms = 3348;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 17800;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id
    "dratini row 2 blind presses: 5 s for the recap, taken from the claim's \
     wait"
    "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, wait 5000, A \
     200/1300, A 200/1300, Down 100/300, Down 100/300, wait 400, wait 400, \
     wait 400, A 200/4600, A 200/2800"
    long;
  let middling =
    Gift_rng.blind_presses ~prize_row:2
      {
        seed_delay_ms = 33033;
        csf_delay_ms = 3348;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 12200;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id
    "dratini row 2, a 4 s wait: the lead takes 2 s, the YES/NO keeps 2 s"
    "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, wait 2000, A \
     200/1300, A 200/1300, Down 100/300, Down 100/300, wait 400, wait 400, \
     wait 400, A 200/2000, A 200/2800"
    middling;
  check_eq ~show:Fun.id "switch resume press" "A 80/0"
    (command_text Rng_reset.switch_resume_press);
  check_eq ~show:Fun.id "switch default seeds" "rng_seeds_switch_fr_eng.json"
    (Wild_rng_plan.default_seeds_for_model "switch");
  check_eq ~show:Fun.id "mgba default seeds" "rng_seeds_mgba_sevii_save.json"
    (Wild_rng_plan.default_seeds_for_model "mgba");
  check_eq ~show:Fun.id "leafgreen switch seeds" "rng_seeds_switch_lg_eng.json"
    (Wild_rng_plan.default_seeds_for_model ~version:"leafgreen" "switch");
  check_eq ~show:Fun.id "game=leafgreen" "leafgreen"
    (Wild_rng_plan.version_of_options
       (Result.get_ok
          (Run_options.check
             [ Frlg_actions.Census_ledger.game_declared ]
             [ ("game", "leafgreen") ])))

let format_counters_log history =
  history |> List.rev
  |> List.map (fun items ->
         items
         |> List.map (fun (c : Wire.Watch.counter) ->
                Printf.sprintf "%s=%s" c.label c.value)
         |> String.concat " ")
  |> String.concat " -> "

let test_run () =
  let run_case ~claim_ok ~shiny_on ~attempts ~party =
    let n = ref 0 in
    let checked_slots = ref [] in
    let emitted = ref [] in
    let steps : Gift_rng.game_steps =
      {
        claim_prize =
          (fun () ->
            incr n;
            claim_ok);
        shiny_at =
          (fun slot ->
            checked_slots := slot :: !checked_slots;
            !n = shiny_on);
        log = ignore;
        show_counters = (fun items -> emitted := items :: !emitted);
      }
    in
    let r = Gift_rng.run steps ~attempts ~party in
    (r, List.rev !checked_slots, format_counters_log !emitted)
  in
  let r1, slots1, c1 =
    run_case ~claim_ok:true ~shiny_on:1 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "shiny on attempt 1" None
    (Gift_rng.failure_code r1.end_);
  check_eq ~show:string_of_int "attempts=1" 1 r1.attempts;
  check_eq
    ~show:(fun xs -> String.concat "," (List.map string_of_int xs))
    "checked slot 6" [ 6 ] slots1;
  check_eq ~show:Fun.id "counters for shiny on attempt 1"
    "attempt=1/3 phase=reset -> attempt=1/3 phase=summary -> attempt=1/3 \
     phase=shiny"
    c1;

  let r2, slots2, c2 =
    run_case ~claim_ok:true ~shiny_on:2 ~attempts:3 ~party:5
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "shiny on attempt 2" None
    (Gift_rng.failure_code r2.end_);
  check_eq ~show:string_of_int "attempts=2" 2 r2.attempts;
  check_eq
    ~show:(fun xs -> String.concat "," (List.map string_of_int xs))
    "checked slot 6 twice" [ 6; 6 ] slots2;
  check_eq ~show:Fun.id "counters for shiny on attempt 2"
    "attempt=1/3 phase=reset -> attempt=1/3 phase=summary -> attempt=2/3 \
     phase=reset -> attempt=2/3 phase=summary -> attempt=2/3 phase=shiny"
    c2;

  let r3, _, c3 = run_case ~claim_ok:true ~shiny_on:99 ~attempts:2 ~party:5 in
  check_eq
    ~show:(Option.value ~default:"ok")
    "all misses" (Some "gift_rng_not_shiny")
    (Gift_rng.failure_code r3.end_);
  check_eq ~show:string_of_int "attempts=2 on miss" 2 r3.attempts;
  check_eq ~show:Fun.id "counters for all misses"
    "attempt=1/2 phase=reset -> attempt=1/2 phase=summary -> attempt=2/2 \
     phase=reset -> attempt=2/2 phase=summary"
    c3;

  let r4, _, c4 = run_case ~claim_ok:false ~shiny_on:1 ~attempts:2 ~party:5 in
  check_eq
    ~show:(Option.value ~default:"ok")
    "claim failed" (Some "gift_rng_claim_failed")
    (Gift_rng.failure_code r4.end_);
  check_eq ~show:Fun.id "counters for claim failed" "attempt=1/2 phase=reset" c4;

  let r5, slots5, c5 =
    run_case ~claim_ok:true ~shiny_on:1 ~attempts:2 ~party:6
  in
  check_eq
    ~show:(Option.value ~default:"ok")
    "party full" (Some "gift_rng_party_full")
    (Gift_rng.failure_code r5.end_);
  check_eq ~show:string_of_int "party full checks 0 slots" 0
    (List.length slots5);
  check_eq ~show:Fun.id "counters for party full" "" c5

let test_surf_request () =
  match Action_requests.decode Mart_plan.empty "surf" (obj "{}") with
  | Ok Action_requests.Surf ->
      check_eq ~show:Fun.id "surf to_string" "surf onto water"
        (Action_requests.to_string Action_requests.Surf);
      check_eq
        ~show:(Option.value ~default:"none")
        "surf needs soul badge" (Some "soul")
        (Action_args.badge_needed "surf")
  | Ok other ->
      failwith ("expected Surf, got " ^ Action_requests.to_string other)
  | Error c ->
      failwith
        ("surf decode failed: " ^ Pokemon_engine.Failure.cause_to_string c)

let test_frame_model_auto_selection () =
  let fallback : Wild_rng_plan.trainer_ids =
    { tid = Some 12345; sid = Some 54321 }
  in
  check_eq ~show:Fun.id "switch backend -> switch model" "switch"
    (Wild_rng_plan.frame_model_for_backend "switch");
  check_eq ~show:Fun.id "mgba backend -> mgba model" "mgba"
    (Wild_rng_plan.frame_model_for_backend "mgba");
  check_eq ~show:Fun.id "other backend -> mgba model" "mgba"
    (Wild_rng_plan.frame_model_for_backend "view");
  let wild_omitted =
    obj
      {|{"method": "surf", "species": "psyduck", "location": "viridian_city"}|}
  in
  let wild_on_switch =
    Result.get_ok
      (Wild_rng_plan.decode ~fallback ~default_frame_model:"switch" wild_omitted)
  in
  check_eq ~show:Fun.id "wild_rng omitted on switch" "switch"
    wild_on_switch.frame_model;
  let wild_on_mgba =
    Result.get_ok
      (Wild_rng_plan.decode ~fallback ~default_frame_model:"mgba" wild_omitted)
  in
  check_eq ~show:Fun.id "wild_rng omitted on mgba" "mgba"
    wild_on_mgba.frame_model;
  let wild_explicit_mgba =
    Result.get_ok
      (Wild_rng_plan.decode ~fallback ~default_frame_model:"switch"
         (obj
            {|{"species": "ekans", "location": "route_10",
               "frame_model": "mgba"}|}))
  in
  check_eq ~show:Fun.id "wild_rng explicit mgba preserved on switch" "mgba"
    wild_explicit_mgba.frame_model;
  let wild_explicit_switch =
    Result.get_ok
      (Wild_rng_plan.decode ~fallback ~default_frame_model:"mgba"
         (obj
            {|{"species": "ekans", "location": "route_10",
               "frame_model": "switch"}|}))
  in
  check_eq ~show:Fun.id "wild_rng explicit switch preserved on mgba" "switch"
    wild_explicit_switch.frame_model;
  let gift_omitted = obj {|{"species": "scyther", "prize_row": "3"}|} in
  let gift_on_switch =
    Result.get_ok
      (Gift_rng.decode ~fallback ~default_frame_model:"switch" gift_omitted)
  in
  check_eq ~show:Fun.id "gift_rng omitted on switch" "switch"
    gift_on_switch.frame_model;
  let gift_on_mgba =
    Result.get_ok
      (Gift_rng.decode ~fallback ~default_frame_model:"mgba" gift_omitted)
  in
  check_eq ~show:Fun.id "gift_rng omitted on mgba" "mgba"
    gift_on_mgba.frame_model;
  let gift_explicit_mgba =
    Result.get_ok
      (Gift_rng.decode ~fallback ~default_frame_model:"switch"
         (obj {|{"species": "scyther", "prize_row": 3, "frame_model": "mgba"}|}))
  in
  check_eq ~show:Fun.id "gift_rng explicit mgba preserved on switch" "mgba"
    gift_explicit_mgba.frame_model;
  let gift_explicit_switch =
    Result.get_ok
      (Gift_rng.decode ~fallback ~default_frame_model:"mgba"
         (obj
            {|{"species": "scyther", "prize_row": 3, "frame_model": "switch"}|}))
  in
  check_eq ~show:Fun.id "gift_rng explicit switch preserved on mgba" "switch"
    gift_explicit_switch.frame_model

(* The offset scores, not the fork's mean: the same hit twice (seed +1 frame,
   advance +25) from the moved aim implies an offset twice as far, which no
   miss shares; the first, nearer the start (the prior), keeps the offsets
   (the fork's mean would give boot -25, in-game -38). *)
let test_repeated_miss ~plan ~goal obs =
  let record cal =
    Gift_calibration.record ~log:ignore ~label:"Gift RNG"
      ~species:plan.Gift_rng.species ~target:goal cal obs
  in
  let start =
    Gift_calibration.start ~frame_model:"switch" ~boot_offset_ms:0
      ~ingame_offset:0 ()
  in
  let once = record start in
  let twice = record once in
  let check name ~boot ~ingame c =
    check_eq ~show:string_of_int
      (name ^ ": boot_offset_ms")
      boot
      (Gift_calibration.boot_offset_ms c);
    check_eq ~show:string_of_int (name ^ ": ingame_offset") ingame
      (Gift_calibration.ingame_offset c)
  in
  check "one miss" ~boot:(-17) ~ingame:(-25) once;
  check "the same miss again: kept" ~boot:(-17) ~ingame:(-25) twice

let test_miss_calibration () =
  let fallback : Wild_rng_plan.trainer_ids =
    { tid = Some 12345; sid = Some 54321 }
  in
  let plan =
    Result.get_ok
      (Gift_rng.decode ~fallback
         (obj
            {|{"species": "scyther", "prize_row": 3, "frame_model": "switch"}|}))
  in
  let target = Result.get_ok (Gift_rng.target plan) in
  let delays, seeds =
    Result.get_ok
      (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
         ~seed_shift:plan.seed_shift)
  in
  let target_idx =
    Option.get
      (Frlg_rng.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:target.seed
         ~table_delay_ms:target.table_delay_ms)
  in
  let miss_idx = target_idx + 1 in
  let miss_adv = target.advance + 25 in
  let gen =
    Frlg_rng.Pokemon_generation.pokemon_of_state
      (Frlg_rng.Rng_state.of_seed ~seed:seeds.(miss_idx) ~advance:miss_adv
         Method1)
  in
  let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
  let scyther = Option.get (Frlg_rng.Base_stats.find db "scyther") in
  let stats =
    Frlg_rng.Base_stats.compute_stats ~base:scyther.base ~nature:gen.nature
      ~ivs:gen.ivs ~level:25
  in
  let gender : Frlg_rng.Rng_miss_search.gender =
    match
      Frlg_rng.Base_stats.gender_of_pid ~pid:gen.pid
        ~gender_threshold:scyther.gender_threshold
    with
    | Male -> Male
    | Female -> Female
    | Genderless -> Genderless
  in
  let obs : Frlg_rng.Rng_miss_search.observation =
    { nature = Some gen.nature; gender; level = 25; stats = Some stats }
  in
  let cal_path = Filename.temp_file "gp_cal_" ".json" in
  Sys.remove cal_path;
  let logs = ref [] in
  let goal : Rng_miss_calibration.target =
    {
      seeds = plan.seeds;
      seed_shift = plan.seed_shift;
      seed = target.seed;
      delay_ms = target.table_delay_ms;
      advance = target.advance;
    }
  in
  let delta =
    Rng_miss_calibration.report_and_calibrate
      ~log:(fun s -> logs := s :: !logs)
      ~label:"Gift RNG" ~species:plan.species ~encounter:Method1 ~target:goal
      ~persistence:
        (Rng_miss_calibration.persistence ~path:cal_path ~console_id:"console-b"
           ~press_sequence:Gift ~now_s:0.0 ())
      (Rng_miss_calibration.rolling
         ~calibrator:Frlg_rng.Rolling_calibrator.empty ~used_boot_offset_ms:0
         ~used_ingame_offset:0 ~used_csf_offset:0.0)
      obs
  in
  (* One seed row late: the rolling calibrator moves the boot offset one frame
     back. *)
  let expected_delay_delta =
    Float.to_int
      (Float.round Frlg_rng.Rolling_calibrator.default_frame_duration_ms)
  in
  let est = Option.get (snd delta) in
  check_eq ~show:string_of_int "calibrated boot_offset_ms"
    (-expected_delay_delta) est.boot_offset_ms;
  check_eq ~show:string_of_int "calibrated ingame_offset" (-25)
    est.ingame_offset;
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
  check_eq ~show:string_of_int "persisted boot_offset_ms"
    (-expected_delay_delta) persisted.boot_offset_ms;
  check_eq ~show:string_of_int "persisted gift ingame_offset" (-25)
    (Frlg_rng.Switch_rng_calibration.ingame_offset persisted Gift);
  check_eq ~show:string_of_int "wild ingame_offset untouched" 0
    (Frlg_rng.Switch_rng_calibration.ingame_offset persisted Wild);
  test_repeated_miss ~plan ~goal obs;
  if Sys.file_exists cal_path then Sys.remove cal_path

let test_attempt_logging () =
  let fallback : Wild_rng_plan.trainer_ids =
    { tid = Some 12345; sid = Some 54321 }
  in
  let plan =
    Result.get_ok
      (Gift_rng.decode ~fallback
         (obj {|{"species": "scyther", "prize_row": 3, "attempts": 5}|}))
  in
  let tgt = Result.get_ok (Gift_rng.target plan) in
  let logs = ref [] in
  let steps =
    Gift_rng.live_game_steps ~log:(fun s -> logs := s :: !logs) plan tgt
  in
  let exception Stop_at_reset in
  let run_until_reset () =
    try
      Effect.Deep.try_with steps.claim_prize ()
        {
          effc =
            (fun (type a) (eff : a Effect.t) ->
              match eff with
              | Effects.Reset -> Some (fun _k -> raise Stop_at_reset)
              | _ -> None);
        }
      |> ignore
    with Stop_at_reset -> ()
  in
  run_until_reset ();
  run_until_reset ();
  let desc = Frlg_rng.Gift_target.describe tgt in
  check_eq ~show:(String.concat " | ") "gift attempt log lines"
    [
      Printf.sprintf "Gift RNG (attempt 1/5): %s." desc;
      Printf.sprintf "Gift RNG (attempt 2/5): %s." desc;
    ]
    (List.rev !logs)

(* Temporary calibration directory set before OUnit starts (OUnit forbids
   changing the environment inside a test case). *)
let gift_config_dir = Filename.temp_dir "gp_gift_csf_" ""
let () = Unix.putenv "GAMEPILOT_FRLG_CONFIG" gift_config_dir

(* Minimal fake event and Checkpoint_state.t standing in for a Switch
   checkpoint session with no overworld walk or party reads; rng_reset_mode is
   Mgba so attempt 1 performs Effects.Reset followed directly by the blind
   presses in Effects.Submit. *)
let dummy_event : Pokemon_engine.Plan.event =
  {
    id = "gift";
    kind = Named_action [];
    way = None;
    why = "";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let switch_state ~console_id =
  let config : Checkpoint_state.config =
    {
      world = Frlg_overworld_fixtures.Frlg_world.pallet;
      gait = Walking;
      flee = (fun () -> Ok ());
      flags = (fun _ -> false);
      party = None;
      grind_cap = None;
      center = None;
      reload = (fun () -> Ok ());
      program_options = Run_options.none;
      default_frame_model = "switch";
      rng_reset_mode = Rng_reset.Mgba;
      console_id = Some console_id;
      open_stage = Fun.const (Error "no living dex");
      log = ignore;
    }
  in
  Checkpoint_state.create config ~start:None

(* Fake effect handler standing in for the daemon session: acknowledges probe
   subscriptions, counters, and Reset, then captures and stops at attempt 1's
   first Submit batch (the timed blind presses). *)
let capture_first_submit body =
  let submitted = ref None in
  let exception Captured in
  (try
     Effect.Deep.try_with body ()
       {
         effc =
           (fun (type a) (eff : a Effect.t) ->
             match eff with
             | Effects.Subscribe probes ->
                 Some
                   (fun (k : (a, _) Effect.Deep.continuation) ->
                     Effect.Deep.continue k
                       (List.map (fun (p : Wire.probe_spec) -> p.id) probes))
             | Effects.Unsubscribe ids ->
                 Some
                   (fun (k : (a, _) Effect.Deep.continuation) ->
                     Effect.Deep.continue k ids)
             | Effects.Show_counters _ ->
                 Some
                   (fun (k : (a, _) Effect.Deep.continuation) ->
                     Effect.Deep.continue k ())
             | Effects.Reset ->
                 Some
                   (fun (k : (a, _) Effect.Deep.continuation) ->
                     Effect.Deep.continue k 0)
             | Effects.Submit cmds ->
                 Some
                   (fun _k ->
                     submitted := Some (List.map command_text cmds);
                     raise Captured)
             | _ -> None);
       }
   with Captured -> ());
  !submitted

let initial_csf_tests =
  let open OUnit2 in
  let open Matchers in
  let text = equal_to ~printer:Fun.id in
  let bool = equal_to ~printer:string_of_bool in
  "initial_csf"
  >::: [
         ( "gift_rng applies saved csf_offset on attempt 1" >:: fun _ ->
           let console_id = "switch-gift" in
           let entry =
             Frlg_rng.Switch_rng_calibration.with_csf_offset
               Frlg_rng.Switch_rng_calibration.empty_entry Gift_lapras 1.0
           in
           let cal_path = Frlg_rng.Switch_rng_calibration.default_path () in
           assert_that
             (Frlg_rng.Switch_rng_calibration.save ~path:cal_path
                [ (console_id, entry) ])
             (equal_to (Ok ()));
           let args =
             obj
               {|{"species": "lapras", "dialog": "lapras_gift", "tid": 12345,
                  "sid": 54321, "frame_model": "switch", "attempts": 1}|}
           in
           let plan = Result.get_ok (Gift_rng.decode args) in
           let with_csf =
             Result.get_ok (Gift_rng.target ~csf_offset:1.0 plan)
           in
           let without_csf =
             Result.get_ok (Gift_rng.target ~csf_offset:0.0 plan)
           in
           let expected_cmds =
             Gift_rng.dialog_presses ~dialog:Lapras_gift ~prize_row:0
               with_csf.timings
             |> List.map command_text
           in
           let unshifted_cmds =
             Gift_rng.dialog_presses ~dialog:Lapras_gift ~prize_row:0
               without_csf.timings
             |> List.map command_text
           in
           assert_that (expected_cmds <> unshifted_cmds) (bool true);
           let submitted =
             capture_first_submit (fun () ->
                 ignore
                   (Checkpoint_rng_actions.gift_rng (switch_state ~console_id)
                      dummy_event args))
           in
           assert_that submitted
             (is_some_and (elements_are (List.map text expected_cmds))) );
       ]

let () =
  test_decode ();
  test_frame_model_auto_selection ();
  test_target_and_presses ();
  test_run ();
  test_surf_request ();
  test_miss_calibration ();
  test_attempt_logging ();
  OUnit2.run_test_tt_main
    (OUnit2.( >::: ) "gift_rng_suite" [ row_of_species; initial_csf_tests ]);
  print_endline "gift_rng: all passed"

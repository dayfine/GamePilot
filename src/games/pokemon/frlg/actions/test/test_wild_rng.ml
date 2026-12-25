(* The wild_rng action: its args (pure), the blind presses for a target's
   timings (the fork's reset_and_perform_blind_sequence for Sweet Scent), and
   its decisions on fake game steps. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let plan_args =
  {|{"species": "ekans", "location": "route_10", "tid": 12345, "sid": 54321,
     "seeds": "rng_seeds_mgba_sevii_save.json", "seed_shift": 8,
     "frame_model": "mgba",
     "advances": [900, 4000], "ball": "poke-ball", "balls": 8}|}

let plan_args_no_ids =
  {|{"species": "ekans", "location": "route_10",
     "seeds": "rng_seeds_mgba_sevii_save.json", "seed_shift": 8,
     "frame_model": "mgba",
     "advances": [900, 4000], "ball": "poke-ball", "balls": 8}|}

let options_of pairs =
  let decl : Run_options.declared list =
    [
      {
        key = "tid";
        value = Int_range (0, 0xffff);
        presence = Optional;
        doc = "";
      };
      {
        key = "sid";
        value = Int_range (0, 0xffff);
        presence = Optional;
        doc = "";
      };
      {
        key = "ball";
        value =
          One_of [ "poke-ball"; "great-ball"; "ultra-ball"; "luxury-ball" ];
        presence = Optional;
        doc = "";
      };
      {
        key = "balls";
        value = Int_range (1, 999);
        presence = Optional;
        doc = "";
      };
      {
        key = "catch_mode";
        value = One_of [ "throw_only"; "phase1"; "phase2"; "spore_ball" ];
        presence = Optional;
        doc = "";
      };
      {
        key = "cal_ball_row";
        value = Int_range (0, 20);
        presence = Optional;
        doc = "";
      };
      {
        key = "attempts";
        value = Int_range (1, 99);
        presence = Optional;
        doc = "";
      };
      Census_ledger.game_declared;
    ]
  in
  Result.get_ok (Run_options.check decl pairs)

let decode ?options ?fallback json () =
  match Wild_rng_plan.decode ?options ?fallback (obj json) with
  | Ok t ->
      Printf.sprintf
        "%s at %s, ids %d/%d, %s + %d (%s), advances %d..%d, in-game %d: %s"
        t.species t.location t.tid t.sid t.seeds t.seed_shift t.frame_model
        t.min_advance t.max_advance t.ingame_offset
        (Capture_plan.describe t.capture)
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let decoding =
  [
    case "plan args with inline ids" (decode plan_args)
      "ekans at route_10, ids 12345/54321, rng_seeds_mgba_sevii_save.json + 8 \
       (mgba), advances 900..4000, in-game 0: 1 ekans, 25 encounters, 8 \
       poke-ball";
    case "ids from --options when omitted from plan"
      (decode
         ~options:(options_of [ ("tid", "42"); ("sid", "99") ])
         plan_args_no_ids)
      "ekans at route_10, ids 42/99, rng_seeds_mgba_sevii_save.json + 8 \
       (mgba), advances 900..4000, in-game 0: 1 ekans, 25 encounters, 8 \
       poke-ball";
    case "ball and balls overridden by --options"
      (decode
         ~options:
           (options_of
              [
                ("tid", "42");
                ("sid", "99");
                ("ball", "great-ball");
                ("balls", "12");
              ])
         plan_args_no_ids)
      "ekans at route_10, ids 42/99, rng_seeds_mgba_sevii_save.json + 8 \
       (mgba), advances 900..4000, in-game 0: 1 ekans, 25 encounters, 12 \
       great-ball";
    case "--options overrides plan and fallback"
      (decode
         ~options:(options_of [ ("tid", "7"); ("sid", "8") ])
         ~fallback:{ tid = Some 10; sid = Some 20 }
         plan_args)
      "ekans at route_10, ids 7/8, rng_seeds_mgba_sevii_save.json + 8 (mgba), \
       advances 900..4000, in-game 0: 1 ekans, 25 encounters, 8 poke-ball";
    case "fallback used when plan and --options omit ids"
      (decode ~fallback:{ tid = Some 10; sid = Some 20 } plan_args_no_ids)
      "ekans at route_10, ids 10/20, rng_seeds_mgba_sevii_save.json + 8 \
       (mgba), advances 900..4000, in-game 0: 1 ekans, 25 encounters, 8 \
       poke-ball";
    case "missing tid fails clearly" (decode plan_args_no_ids)
      "bad_args: wild_rng: missing tid (pass --options tid=N, set \
       GAMEPILOT_FRLG_TID, or set it in trainer_ids.json)";
    case "missing sid fails clearly"
      (decode ~fallback:{ tid = Some 10; sid = None } plan_args_no_ids)
      "bad_args: wild_rng: missing sid (pass --options sid=N, set \
       GAMEPILOT_FRLG_SID, or set it in trainer_ids.json)";
    case "no seed_shift: 0"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "mgba"}|})
      "ekans at route_10, ids 1/2, x.json + 0 (mgba), advances 900..4000, \
       in-game 0: 1 ekans, 25 encounters, 99 luxury-ball";
    case "an ingame_offset"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "ingame_offset": -1, "frame_model": "mgba"}|})
      "ekans at route_10, ids 1/2, x.json + 0 (mgba), advances 900..4000, \
       in-game -1: 1 ekans, 25 encounters, 99 luxury-ball";
    case "an ingame_offset out of range"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "ingame_offset": 100, "frame_model": "mgba"}|})
      "bad_args: wild_rng: ingame_offset is 100, not -99..99";
    case "a seed_shift out of range"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "seed_shift": -4, "frame_model": "mgba"}|})
      "bad_args: wild_rng: seed_shift is -4, not 0..65535";
    case "a SID out of range"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 70000,
            "seeds": "x.json", "frame_model": "mgba"}|})
      "bad_args: wild_rng: sid is 70000, not 0..65535";
    case "an unknown frame model"
      (decode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "gba"}|})
      "bad_args: wild_rng: frame_model is gba, not mgba or switch";
  ]

(* The presses as "<button> <hold>/<release>" and "wait <ms>". *)
let command_text = function
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms

let blind () =
  Wild_rng_steps.blind_presses
    {
      seed_delay_ms = 33033;
      csf_delay_ms = 3348;
      recap_delay_ms = 1450;
      teachy_delay_ms = 0;
      ingame_delay_ms = 10129;
    }
  |> List.map command_text |> String.concat ", "

let title_parity ?(seed_delay_ms = 50920) ?(advances = 1554) csf_offset () =
  let timings =
    Result.get_ok
      (Frlg_rng.Rng_timings.sweet_scent Frlg_rng.Rng_timings.switch
         ~seed_delay_ms ~advances ~use_teachy_tv:false
         { Frlg_rng.Rng_timings.no_calibrations with csf_offset })
  in
  Wild_rng_steps.title_presses timings
  |> List.map command_text |> String.concat ", "

let static_title_parity ~seed_delay_ms ~advances csf_offset () =
  let timings =
    Result.get_ok
      (Frlg_rng.Rng_timings.static Frlg_rng.Rng_timings.switch ~seed_delay_ms
         ~advances ~use_teachy_tv:false
         { Frlg_rng.Rng_timings.no_calibrations with csf_offset })
  in
  Wild_rng_steps.title_presses timings
  |> List.map command_text |> String.concat ", "

let presses =
  [
    case "the seed 08F5 target's presses" blind
      "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, Start 200/300, \
       Down 200/300, A 200/1000, Up 200/300, Up 200/300, A 200/300, Down \
       200/2729, A 200/800";
    case "switch even parity title_presses (csf_offset = 0)" (title_parity 0.0)
      "wait 50075, A 3000/0, wait 333, A 50/1450, B 50/2450";
    case "switch odd parity title_presses (csf_offset = 1) shifts recap wait"
      (title_parity 1.0) "wait 50075, A 3000/0, wait 333, A 50/1467, B 50/2450";
    case "console B Electrode #1 5217/1015 title_presses (csf_offset = 0)"
      (static_title_parity ~seed_delay_ms:30754 ~advances:1015 0.0)
      "wait 29909, A 3000/0, wait 333, A 50/1450, B 50/2450";
    case "console B Electrode #1 5217/1015 title_presses (csf_offset = 1)"
      (static_title_parity ~seed_delay_ms:30754 ~advances:1015 1.0)
      "wait 29909, A 3000/0, wait 333, A 50/1467, B 50/2450";
    case "console B Electabuzz 4ADF/1732 title_presses (csf_offset = 0)"
      (title_parity ~seed_delay_ms:35187 ~advances:1732 0.0)
      "wait 34342, A 3000/0, wait 333, A 50/1450, B 50/2450";
    case "console B Electabuzz 4ADF/1732 title_presses (csf_offset = 1)"
      (title_parity ~seed_delay_ms:35187 ~advances:1732 1.0)
      "wait 34342, A 3000/0, wait 333, A 50/1467, B 50/2450";
  ]

let capture_result end_ : Capture.result =
  {
    end_;
    encounters = 1;
    balls_thrown = 1;
    caught =
      (if end_ = Capture.All_caught then
         [ { species = Some "ekans"; destination = Party } ]
       else []);
  }

(* The steps it took, and how it ended. *)
let decide ~capture_end ~shiny ~party () =
  let steps = ref [] in
  let game_steps : Wild_rng.game_steps =
    {
      catch =
        (fun _ ~party ->
          steps := Printf.sprintf "catch (party %d)" party :: !steps;
          capture_result capture_end);
      policy_catch = None;
      keep_plain = false;
      summary_at =
        (fun slot ->
          steps := Printf.sprintf "summary %d" slot :: !steps;
          if shiny then Star "ekans" else No_star None);
      log = ignore;
      show_counters = ignore;
    }
  in
  let plan =
    match Wild_rng_plan.decode (obj plan_args) with
    | Ok p -> { p.capture with max_encounters = 1 }
    | Error _ -> failwith "plan"
  in
  let r = Wild_rng.run game_steps plan ~party in
  String.concat ", " (List.rev !steps)
  ^ ": "
  ^ Option.value (Wild_rng.failure_code r.end_) ~default:"passes"

let reading_of verdict : Frlg_readers.Shiny_encounter_reader.reading =
  { verdict; wild_intro_ms = Some 2750.; phase = Intro_complete }

let decide_policy ?(found = true) ?unlisted ?intro_verdict ~catch_outcome
    ?(finish_ok = true) ?finish_error ?summary_error ~shiny ~party () =
  let steps = ref [] in
  let add s = steps := s :: !steps in
  let fail_with code = Menu_input.fail code "it did not come up" in
  let detect_shiny =
    Option.map
      (fun v () ->
        add ("intro " ^ Frlg_readers.Shiny_encounter_reader.verdict_to_string v);
        reading_of v)
      intro_verdict
  in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          add "find";
          found);
      detect_shiny;
      on_miss =
        (fun ~party ->
          add (Printf.sprintf "on_miss(party=%d)" party);
          None);
      leave_shiny = Fun.const unlisted;
      catch_battle =
        (fun ~shiny:_ ->
          add "catch_battle";
          catch_outcome);
      finish_catch =
        (fun _ ->
          add "finish_catch";
          Option.iter fail_with finish_error;
          finish_ok);
      hand_over = (fun reason -> add ("hand_over: " ^ reason));
    }
  in
  let game_steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "legacy catch should not run");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at =
        (fun slot ->
          add (Printf.sprintf "summary %d" slot);
          Option.iter fail_with summary_error;
          if shiny then Star "ekans" else No_star None);
      log = ignore;
      show_counters = ignore;
    }
  in
  let plan =
    match Wild_rng_plan.decode (obj plan_args) with
    | Ok p -> { p.capture with max_encounters = 1 }
    | Error _ -> failwith "plan"
  in
  let r = Wild_rng.run game_steps plan ~party in
  let cap_balls =
    match r.capture with
    | None -> "none"
    | Some c -> Printf.sprintf "%d" c.balls_thrown
  in
  Printf.sprintf "%s => %s (balls=%s)"
    (String.concat ", " (List.rev !steps))
    (Option.value (Wild_rng.failure_code r.end_) ~default:"passes")
    cap_balls

(* Two attempts, each a miss whose calibration catch reads [reading]. A miss may
   be caught with a Master Ball, which only the reset gives back: nothing comes
   between that catch and the next attempt's reset (find_encounter), and the
   last attempt fails, so the run never saves (test_console_runs: a failed event
   returns to the last save). *)
let missed_twice ?(keep_plain = false) reading () =
  let steps = ref [] in
  let add s = steps := s :: !steps in
  let battle : Pokemon_catch.Catch_runner.summary =
    { turns = 1; balls_thrown = 1; switches = 0; heals = 0 }
  in
  let unexpected step = add ("unexpected " ^ step) in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          add "reset";
          true);
      detect_shiny = Some (fun () -> reading_of Not_shiny);
      on_miss =
        (fun ~party:_ ->
          add "calibration catch";
          Some { Wild_rng.reading; battle });
      leave_shiny = Fun.const None;
      catch_battle =
        (fun ~shiny:_ ->
          unexpected "catch";
          Caught battle);
      finish_catch =
        (fun _ ->
          unexpected "finish";
          true);
      hand_over = (fun _ -> unexpected "hand-over");
    }
  in
  let game_steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "legacy catch should not run");
      policy_catch = Some pc;
      keep_plain;
      summary_at =
        (fun _ ->
          unexpected "summary";
          reading);
      log = ignore;
      show_counters = ignore;
    }
  in
  let plan = (Result.get_ok (Wild_rng_plan.decode (obj plan_args))).capture in
  let r = Wild_rng.run game_steps { plan with max_encounters = 2 } ~party:4 in
  Printf.sprintf "%s => %s"
    (String.concat ", " (List.rev !steps))
    (Option.value (Wild_rng.failure_code r.end_) ~default:"passes")

let caught_summary : Pokemon_catch.Catch_runner.summary =
  { turns = 4; balls_thrown = 2; switches = 1; heals = 0 }

let keep_plain_of json () =
  match Wild_rng_plan.decode (obj json) with
  | Ok t -> string_of_bool t.keep_plain
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let ekans_with arg =
  Printf.sprintf
    {|{"species": "ekans", "location": "route_10", "tid": 12345, "sid": 54321%s}|}
    arg

let skips_others_of json () =
  match Wild_rng_plan.decode (obj json) with
  | Ok t -> string_of_bool t.capture.skip_other_shinies
  | Error cause -> Pokemon_engine.Failure.cause_to_string cause

let keep_plain_decoding =
  [
    case "keep_plain is off by default" (keep_plain_of (ekans_with "")) "false";
    case "other shinies are not skipped by default"
      (skips_others_of (ekans_with ""))
      "false";
    case "skip_other_shinies on"
      (skips_others_of (ekans_with {|, "skip_other_shinies": true|}))
      "true";
    case "keep_plain on"
      (keep_plain_of (ekans_with {|, "keep_plain": true|}))
      "true";
    case "keep_plain takes a boolean only"
      (keep_plain_of (ekans_with {|, "keep_plain": "yes"|}))
      "bad_args: wild_rng: keep_plain is not true or false.";
  ]

let calibration_catch_of json () =
  match Wild_rng_plan.decode (obj json) with
  | Ok { calibration_catch = Spore_first; _ } -> "spore first"
  | Ok { calibration_catch = Balls_only; _ } -> "balls only"
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let balls_only_with fields =
  calibration_catch_of
    (ekans_with ({|, "calibration_catch": "throw_only", |} ^ fields))

let attacks mode =
  "bad_args: wild_rng: calibration_catch throw_only is for a lead without \
   Spore, but catch_mode " ^ mode
  ^ " uses its move 1 on the shiny: use catch_mode throw_only"

let unused reason =
  "bad_args: wild_rng: calibration_catch throw_only does nothing here: "
  ^ reason

let calibration_catch_decoding =
  [
    case "a miss is caught Spore first by default"
      (calibration_catch_of (ekans_with ""))
      "spore first";
    case "calibration_catch throw_only: balls only"
      (calibration_catch_of
         (ekans_with {|, "calibration_catch": "throw_only"|}))
      "balls only";
    case "calibration_catch takes the two names only"
      (calibration_catch_of (ekans_with {|, "calibration_catch": "tackle"|}))
      "bad_args: wild_rng: calibration_catch is tackle, not spore or throw_only";
    case "throw_only with phase1 on another move: balls only"
      (balls_only_with {|"catch_mode": "phase1", "status_move": 3|})
      "balls only";
    case "throw_only with phase1 on move 1: refused"
      (balls_only_with {|"catch_mode": "phase1"|})
      (attacks "phase1");
    case "throw_only with phase2 on move 1: refused"
      (balls_only_with {|"catch_mode": "phase2", "status_move": 1|})
      (attacks "phase2");
    case "throw_only with spore_ball, whatever move is named: refused"
      (balls_only_with {|"catch_mode": "spore_ball", "status_move": 3|})
      (attacks "spore_ball");
    case "throw_only without the visual shiny check: refused"
      (balls_only_with {|"visual_shiny_check": false|})
      (unused "no miss is caught without visual_shiny_check");
    case "throw_only on mGBA without the visual shiny check: refused"
      (balls_only_with {|"frame_model": "mgba", "keep_plain": true|})
      (unused "no miss is caught without visual_shiny_check");
    case "throw_only on mGBA without keep_plain: refused"
      (balls_only_with {|"frame_model": "mgba", "visual_shiny_check": true|})
      (unused "no miss is caught on mGBA without keep_plain");
    case "throw_only on mGBA with both: balls only"
      (balls_only_with
         {|"frame_model": "mgba", "visual_shiny_check": true,
           "keep_plain": true|})
      "balls only";
    case "throw_only in the Safari Zone: refused"
      (calibration_catch_of
         {|{"species": "tauros", "location": "safari_zone_entrance",
            "tid": 1, "sid": 2, "ball": "safari-ball",
            "calibration_catch": "throw_only"}|})
      (unused "the Safari Zone's catch has its own turns");
  ]

let policy_decoding =
  let decode_mode json () =
    match Wild_rng_plan.decode (obj json) with
    | Ok t ->
        let mode =
          match t.catch_mode with
          | Throw_only -> "throw_only"
          | Catch_policy { policy; _ } ->
              Printf.sprintf "policy(ball=%s,wall=%b)" policy.ball_name
                (Option.is_some policy.wall)
        in
        Printf.sprintf "%s visual=%b boot=%d shift=%d ingame=%d" mode
          t.visual_shiny_check t.boot_offset_ms t.seed_shift t.ingame_offset
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  let decode_calibrated () =
    match
      Wild_rng_plan.decode
        (obj
           {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
              "seeds": "x.json", "frame_model": "switch",
              "catch_mode": "phase1", "visual_shiny_check": true,
              "ball": "luxury-ball"}|})
    with
    | Ok t ->
        let cal : Frlg_rng.Switch_rng_calibration.entry =
          {
            boot_offset_ms = -50;
            seed_shift = 4;
            ingame_offsets = [ (Wild, -2); (Static_poke_flute, 3) ];
            csf_offsets = [];
            miss_history = [];
            landing_parities = [];
            locations = [];
            egg_histories = [];
            updated_at = "2026-11-27T00:00:00Z";
          }
        in
        let t = Wild_rng_plan.apply_calibration cal t in
        Printf.sprintf "visual=%b boot=%d shift=%d ingame=%d"
          t.visual_shiny_check t.boot_offset_ms t.seed_shift t.ingame_offset
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  [
    case "phase1 catch_mode with visual shiny check"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "switch",
            "catch_mode": "phase1", "visual_shiny_check": true,
            "ball": "luxury-ball"}|})
      "policy(ball=luxury-ball,wall=false) visual=true boot=0 shift=0 ingame=0";
    case "phase2 catch_mode on switch defaults visual_shiny_check to true"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "switch",
            "catch_mode": "phase2", "ball": "ultra-ball"}|})
      "policy(ball=ultra-ball,wall=false) visual=true boot=0 shift=0 ingame=0";
    case "visual_shiny_check=false overrides switch policy default"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "switch",
            "catch_mode": "phase2", "visual_shiny_check": false,
            "ball": "ultra-ball"}|})
      "policy(ball=ultra-ball,wall=false) visual=false boot=0 shift=0 ingame=0";
    case "mgba policy catch_mode defaults visual_shiny_check to false"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "mgba",
            "catch_mode": "phase2", "ball": "ultra-ball"}|})
      "policy(ball=ultra-ball,wall=false) visual=false boot=0 shift=0 ingame=0";
    case "switch throw_only still catches misses to calibrate"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "switch",
            "catch_mode": "throw_only"}|})
      "throw_only visual=true boot=0 shift=0 ingame=0";
    case "mgba throw_only keeps the plain capture"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "mgba",
            "catch_mode": "throw_only"}|})
      "throw_only visual=false boot=0 shift=0 ingame=0";
    case "spore_ball catch_mode spores without false swipe or wall"
      (fun () ->
        let options =
          options_of
            [
              ("tid", "1");
              ("sid", "2");
              ("ball", "luxury-ball");
              ("catch_mode", "spore_ball");
              ("cal_ball_row", "1");
            ]
        in
        let json =
          {|{"species": "ekans", "location": "route_10",
             "frame_model": "switch"}|}
        in
        match Wild_rng_plan.decode ~options (obj json) with
        | Ok t -> (
            match t.catch_mode with
            | Throw_only -> "throw_only"
            | Catch_policy { policy; _ } ->
                Printf.sprintf
                  "status=%b swiper=%b wall=%b reapply=%b hp=%.1f/%.1f \
                   visual=%b cal_row=%d"
                  (Option.is_some policy.status_setter)
                  (Option.is_some policy.false_swiper)
                  (Option.is_some policy.wall)
                  policy.reapply_status policy.foe_hp_target
                  policy.foe_hp_rechip t.visual_shiny_check
                  (Option.value t.cal_ball_row ~default:(-1)))
        | Error c -> Pokemon_engine.Failure.cause_to_string c)
      "status=true swiper=false wall=false reapply=true hp=1.0/1.0 visual=true \
       cal_row=1";
    case "invalid catch_mode rejected"
      (decode_mode
         {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
            "seeds": "x.json", "frame_model": "switch",
            "catch_mode": "master_only"}|})
      "bad_args: wild_rng: catch_mode is master_only, not throw_only, phase1, \
       phase2, or spore_ball";
    case "apply_calibration updates switch plan offsets" decode_calibrated
      "visual=true boot=-50 shift=4 ingame=-2";
    case "--options overrides catch_mode, attempts, ball, and balls"
      (fun () ->
        let options =
          options_of
            [
              ("tid", "1");
              ("sid", "2");
              ("ball", "luxury-ball");
              ("balls", "30");
              ("catch_mode", "phase1");
              ("attempts", "10");
            ]
        in
        match Wild_rng_plan.decode ~options (obj plan_args_no_ids) with
        | Ok t ->
            let mode =
              match t.catch_mode with
              | Throw_only -> "throw_only"
              | Catch_policy { policy; _ } ->
                  Printf.sprintf "policy(ball=%s,max_balls=%d)" policy.ball_name
                    policy.max_balls
            in
            Printf.sprintf "%s attempts=%d" mode t.capture.max_encounters
        | Error c -> Pokemon_engine.Failure.cause_to_string c)
      "policy(ball=luxury-ball,max_balls=30) attempts=10";
    case "apply_timing_delta shifts seed_delay_ms by exact ms"
      (fun () ->
        let base =
          Result.get_ok
            (Wild_rng_plan.decode
               (obj
                  {|{"species": "ekans", "location": "route_10", "tid": 12345,
                     "sid": 54321, "frame_model": "switch"}|}))
        in
        let t0 = Result.get_ok (Wild_rng_plan.target base) in
        let shifted =
          Wild_rng_plan.apply_timing_delta ~boot_delta_ms:(-8) ~ingame_delta:0
            base
        in
        let t1 = Result.get_ok (Wild_rng_plan.target shifted) in
        Printf.sprintf "delta_ms=%d"
          (t1.timings.seed_delay_ms - t0.timings.seed_delay_ms))
      "delta_ms=-8";
    case "min_seed_ms skips the seed table's earlier rows"
      (fun () ->
        let paras min =
          Printf.sprintf
            {|{"species": "paras", "location": "mt_moon_b1f", "tid": 12345,
               "sid": 54321, "frame_model": "switch"%s}|}
            (if min = 0 then "" else Printf.sprintf {|, "min_seed_ms": %d|} min)
        in
        let soonest min =
          let plan = Result.get_ok (Wild_rng_plan.decode (obj (paras min))) in
          let t = Result.get_ok (Wild_rng_plan.target plan) in
          Printf.sprintf "%04X at %d" t.seed t.table_delay_ms
        in
        soonest 0 ^ "; " ^ soonest 31300)
      "199A at 31271; E665 at 31654";
  ]

let policy_decisions =
  [
    case "visual shiny hit -> catch -> summary star confirmed"
      (decide_policy ~intro_verdict:Shiny ~catch_outcome:(Caught caught_summary)
         ~shiny:true ~party:5)
      "find, intro shiny, catch_battle, finish_catch, summary 6 => passes \
       (balls=2)";
    case "visual non-shiny miss skips catch & throws 0 balls, runs on_miss"
      (decide_policy ~intro_verdict:Not_shiny
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~party:5)
      "find, intro not_shiny, on_miss(party=5) => wild_rng_not_shiny_intro \
       (balls=none)";
    case "a miss caught as the plain target: only the reset follows, no pass"
      (missed_twice (No_star (Some "ekans")))
      "reset, calibration catch, reset, calibration catch => \
       wild_rng_not_shiny_intro";
    case "a miss caught with a star read: only the reset follows, no pass"
      (missed_twice (Star "ekans"))
      "reset, calibration catch, reset, calibration catch => \
       wild_rng_not_shiny_intro";
    case "keep_plain: such a catch is kept (it takes no Master Ball)"
      (missed_twice ~keep_plain:true (No_star (Some "ekans")))
      "reset, calibration catch => passes";
    case "visual unknown still catches and checks summary star guard"
      (decide_policy ~intro_verdict:Unknown
         ~catch_outcome:(Caught caught_summary) ~shiny:false ~party:5)
      "find, intro unknown, catch_battle, finish_catch, summary 6 => \
       wild_rng_not_shiny (balls=2)";
    case "policy catch without visual check catches and checks summary"
      (decide_policy ~catch_outcome:(Caught caught_summary) ~shiny:true ~party:4)
      "find, catch_battle, finish_catch, summary 5 => passes (balls=2)";
    case "a shiny's catch pause: it stays on the screen"
      (decide_policy ~intro_verdict:Shiny
         ~catch_outcome:
           (Paused { reason = "max turns reached"; summary = caught_summary })
         ~shiny:true ~party:5)
      "find, intro shiny, catch_battle, hand_over: the catch paused: max turns \
       reached => needs_takeover (balls=none)";
    case "a shiny's catch out of balls: it stays on the screen"
      (decide_policy ~intro_verdict:Shiny
         ~catch_outcome:(No_balls caught_summary) ~shiny:true ~party:5)
      "find, intro shiny, catch_battle, hand_over: the bag has no ball for it \
       => needs_takeover (balls=none)";
    case "a shiny's battle that was lost: it is gone"
      (decide_policy ~intro_verdict:Shiny
         ~catch_outcome:
           (Failed { reason = "battle lost"; summary = caught_summary })
         ~shiny:true ~party:5)
      "find, intro shiny, catch_battle => wild_rng_shiny_lost (balls=none)";
    case "an unknown intro's failed catch: it stays on the screen"
      (decide_policy ~intro_verdict:Unknown
         ~catch_outcome:
           (Failed { reason = "could not heal"; summary = caught_summary })
         ~shiny:true ~party:5)
      "find, intro unknown, catch_battle, hand_over: the catch failed: could \
       not heal => needs_takeover (balls=none)";
    case "a shiny's battle that ended uncaught: it was lost"
      (decide_policy ~intro_verdict:Shiny
         ~catch_outcome:(Foe_fainted caught_summary) ~shiny:true ~party:5)
      "find, intro shiny, catch_battle => wild_rng_shiny_lost (balls=none)";
    case "a shiny the hunt does not list stays on the screen"
      (decide_policy ~intro_verdict:Shiny ~unlisted:(Hand_over "nidorino")
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~party:5)
      "find, intro shiny, hand_over: the foe is nidorino, which this hunt does \
       not list => needs_takeover (balls=none)";
    case "a shiny the plan skips is reset away"
      (decide_policy ~intro_verdict:Shiny ~unlisted:(Skip "nidorino")
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~party:5)
      "find, intro shiny => wild_rng_shiny_not_kept (balls=none)";
    case "a caught shiny whose dialogs did not end is handed over"
      (decide_policy ~intro_verdict:Shiny ~catch_outcome:(Caught caught_summary)
         ~finish_ok:false ~shiny:true ~party:5)
      "find, intro shiny, catch_battle, finish_catch, hand_over: caught, but \
       the dialogs after it did not end => needs_takeover (balls=none)";
    case "a caught shiny whose overworld did not come up is handed over"
      (decide_policy ~intro_verdict:Shiny ~catch_outcome:(Caught caught_summary)
         ~finish_error:"unsettled" ~shiny:true ~party:5)
      "find, intro shiny, catch_battle, finish_catch, hand_over: caught, but a \
       step after it failed: unsettled: it did not come up => needs_takeover \
       (balls=none)";
    case "a caught shiny whose summary did not open is handed over"
      (decide_policy ~intro_verdict:Unknown
         ~catch_outcome:(Caught caught_summary) ~summary_error:"no_summary"
         ~shiny:true ~party:5)
      "find, intro unknown, catch_battle, finish_catch, summary 6, hand_over: \
       caught, but a step after it failed: no_summary: it did not come up => \
       needs_takeover (balls=none)";
    case "a catch pause with no intro check pauses as before"
      (decide_policy
         ~catch_outcome:
           (Paused { reason = "max turns reached"; summary = caught_summary })
         ~shiny:true ~party:5)
      "find, catch_battle => wild_rng_catch_paused (balls=none)";
    case "no encounter fails before intro check"
      (decide_policy ~found:false ~intro_verdict:Shiny
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~party:5)
      "find => wild_rng_no_encounter (balls=none)";
    case "multi-attempt retries after non-shiny miss and succeeds on attempt 2"
      (fun () ->
        let attempt = ref 0 in
        let steps = ref [] in
        let add s = steps := s :: !steps in
        let pc : Wild_rng.policy_catch_steps =
          {
            find_encounter =
              (fun () ->
                incr attempt;
                add (Printf.sprintf "find#%d" !attempt);
                true);
            detect_shiny = None;
            on_miss = (fun ~party:_ -> None);
            leave_shiny = Fun.const None;
            catch_battle =
              (fun ~shiny:_ ->
                add (Printf.sprintf "catch#%d" !attempt);
                Caught caught_summary);
            finish_catch = (fun _ -> true);
            hand_over = (fun _ -> failwith "no takeover expected");
          }
        in
        let game_steps : Wild_rng.game_steps =
          {
            catch = (fun _ ~party:_ -> failwith "unused");
            policy_catch = Some pc;
            keep_plain = false;
            summary_at =
              (fun _ ->
                let ok = !attempt = 2 in
                add (Printf.sprintf "summary#%d=%b" !attempt ok);
                if ok then Star "ekans" else No_star None);
            log = ignore;
            show_counters = ignore;
          }
        in
        let base = Result.get_ok (Wild_rng_plan.decode (obj plan_args)) in
        let plan = { base.capture with max_encounters = 3 } in
        let r = Wild_rng.run game_steps plan ~party:5 in
        Printf.sprintf "%s => %s"
          (String.concat ", " (List.rev !steps))
          (Option.value (Wild_rng.failure_code r.end_) ~default:"passes"))
      "find#1, catch#1, summary#1=false, find#2, catch#2, summary#2=true => \
       passes";
    case "visual miss runs on_miss (skipping phase1/2) then retries to shiny"
      (fun () ->
        let attempt = ref 0 in
        let steps = ref [] in
        let add s = steps := s :: !steps in
        let pc : Wild_rng.policy_catch_steps =
          {
            find_encounter =
              (fun () ->
                incr attempt;
                add (Printf.sprintf "find#%d" !attempt);
                true);
            detect_shiny =
              Some
                (fun () ->
                  let v =
                    if !attempt = 1 then
                      Frlg_readers.Shiny_encounter_reader.Not_shiny
                    else Shiny
                  in
                  add
                    (Printf.sprintf "intro#%d=%s" !attempt
                       (Frlg_readers.Shiny_encounter_reader.verdict_to_string v));
                  reading_of v);
            on_miss =
              (fun ~party ->
                add (Printf.sprintf "fast_cal#%d(party=%d)" !attempt party);
                None);
            leave_shiny = Fun.const None;
            catch_battle =
              (fun ~shiny:_ ->
                add (Printf.sprintf "policy_catch#%d" !attempt);
                Caught caught_summary);
            finish_catch = (fun _ -> true);
            hand_over = (fun _ -> failwith "no takeover expected");
          }
        in
        let game_steps : Wild_rng.game_steps =
          {
            catch = (fun _ ~party:_ -> failwith "unused");
            policy_catch = Some pc;
            keep_plain = false;
            summary_at =
              (fun slot ->
                add (Printf.sprintf "summary#%d(slot=%d)" !attempt slot);
                Star "ekans");
            log = ignore;
            show_counters = ignore;
          }
        in
        let base = Result.get_ok (Wild_rng_plan.decode (obj plan_args)) in
        let plan = { base.capture with max_encounters = 3 } in
        let r = Wild_rng.run game_steps plan ~party:5 in
        Printf.sprintf "%s => %s"
          (String.concat ", " (List.rev !steps))
          (Option.value (Wild_rng.failure_code r.end_) ~default:"passes"))
      "find#1, intro#1=not_shiny, fast_cal#1(party=5), find#2, intro#2=shiny, \
       policy_catch#2, summary#2(slot=6) => passes";
    case "wild miss calibration recovers exact delta for non-target species"
      (fun () ->
        let plan =
          Result.get_ok
            (Wild_rng_plan.decode
               (obj
                  {|{"species": "ekans", "location": "route_10", "tid": 12345,
                     "sid": 54321, "frame_model": "switch"}|}))
        in
        let tgt = Result.get_ok (Wild_rng_plan.target plan) in
        let slots = Result.get_ok (Wild_rng_plan.slots plan) in
        let delays, seeds =
          Result.get_ok
            (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
               ~seed_shift:plan.seed_shift)
        in
        let idx =
          Option.get
            (Frlg_rng.Rng_miss_search.find_seed_index ~delays ~seeds
               ~seed:tgt.seed ~table_delay_ms:tgt.table_delay_ms)
        in
        let miss_idx = idx + 1 in
        let rec find_non_target adv =
          let st =
            Frlg_rng.Rng_state.of_seed ~seed:seeds.(miss_idx) ~advance:adv
              Method1
          in
          let e =
            Frlg_rng.Wild_encounter.pokemon_of_state st slots ~super_rod:false
          in
          if e.species <> plan.species then (adv, e)
          else find_non_target (adv + 1)
        in
        let miss_adv, enc = find_non_target (tgt.advance + 15) in
        let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
        let bs = Option.get (Frlg_rng.Base_stats.find db enc.species) in
        let stats =
          Frlg_rng.Base_stats.compute_stats ~base:bs.base
            ~nature:enc.pokemon.nature ~ivs:enc.pokemon.ivs ~level:enc.level
        in
        let obs : Frlg_rng.Rng_miss_search.observation =
          {
            nature = Some enc.pokemon.nature;
            gender = Unknown;
            level = enc.level;
            stats = Some stats;
          }
        in
        match
          Rng_miss_calibration.report_and_calibrate ~log:ignore
            ~label:"Wild RNG" ~species:enc.species
            ~encounter:(Wild { slots; super_rod = false })
            ~target:
              {
                seeds = plan.seeds;
                seed_shift = plan.seed_shift;
                seed = tgt.seed;
                delay_ms = tgt.table_delay_ms;
                advance = tgt.advance;
              }
            (Rng_miss_calibration.rolling
               ~calibrator:Frlg_rng.Rolling_calibrator.empty
               ~used_boot_offset_ms:0 ~used_ingame_offset:0 ~used_csf_offset:0.0)
            obs
        with
        | _, None -> "none"
        | _, Some est ->
            (* One seed row late: one frame back. *)
            let expected_boot =
              -Float.to_int
                 (Float.round
                    Frlg_rng.Rolling_calibrator.default_frame_duration_ms)
            in
            let expected_adv = -(miss_adv - tgt.advance) in
            Printf.sprintf "non_target=%b boot_ok=%b adv_ok=%b"
              (enc.species <> plan.species)
              (est.boot_offset_ms = expected_boot)
              (est.ingame_offset = expected_adv))
      "non_target=true boot_ok=true adv_ok=true";
    case "rolling wild calibration logs history count and splits odd csf_offset"
      (fun () ->
        let plan =
          Result.get_ok
            (Wild_rng_plan.decode
               (obj
                  {|{"species": "ekans", "location": "route_10", "tid": 12345,
                     "sid": 54321, "frame_model": "switch"}|}))
        in
        let tgt = Result.get_ok (Wild_rng_plan.target plan) in
        let slots = Result.get_ok (Wild_rng_plan.slots plan) in
        let delays, seeds =
          Result.get_ok
            (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
               ~seed_shift:plan.seed_shift)
        in
        let idx =
          Option.get
            (Frlg_rng.Rng_miss_search.find_seed_index ~delays ~seeds
               ~seed:tgt.seed ~table_delay_ms:tgt.table_delay_ms)
        in
        let miss_idx = idx + 1 in
        let miss_adv = tgt.advance + 15 in
        let st =
          Frlg_rng.Rng_state.of_seed ~seed:seeds.(miss_idx) ~advance:miss_adv
            Method1
        in
        let enc =
          Frlg_rng.Wild_encounter.pokemon_of_state st slots ~super_rod:false
        in
        let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
        let bs = Option.get (Frlg_rng.Base_stats.find db enc.species) in
        let stats =
          Frlg_rng.Base_stats.compute_stats ~base:bs.base
            ~nature:enc.pokemon.nature ~ivs:enc.pokemon.ivs ~level:enc.level
        in
        let obs : Frlg_rng.Rng_miss_search.observation =
          {
            nature = Some enc.pokemon.nature;
            gender = Unknown;
            level = enc.level;
            stats = Some stats;
          }
        in
        let logs = ref [] in
        match
          Rng_miss_calibration.report_and_calibrate
            ~log:(fun s -> logs := s :: !logs)
            ~label:"Wild RNG" ~species:enc.species
            ~encounter:(Wild { slots; super_rod = false })
            ~target:
              {
                seeds = plan.seeds;
                seed_shift = plan.seed_shift;
                seed = tgt.seed;
                delay_ms = tgt.table_delay_ms;
                advance = tgt.advance;
              }
            (Rng_miss_calibration.rolling
               ~calibrator:Frlg_rng.Rolling_calibrator.empty
               ~used_boot_offset_ms:0 ~used_ingame_offset:0 ~used_csf_offset:0.0)
            obs
        with
        | _, None -> "none"
        | _cal, Some est ->
            let _, cals =
              Frame_model_calibration.calibrated_model
                ~boot_offset_ms:est.boot_offset_ms
                ~ingame_offset:est.ingame_offset Frlg_rng.Rng_timings.switch
            in
            let has_history_log =
              List.exists
                (fun s ->
                  String.starts_with ~prefix:"Wild RNG calibration (1 miss(es)"
                    s)
                !logs
            in
            Printf.sprintf "n=%d boot=%d ingame=%d csf=%.1f adj=%.1f logged=%b"
              est.sample_count est.boot_offset_ms est.ingame_offset
              cals.csf_offset cals.ingame_offset has_history_log)
      "n=1 boot=-17 ingame=-15 csf=1.0 adj=-16.0 logged=true";
    case "live_calibrated_game_steps logs 1-based attempt/total on each reset"
      (fun () ->
        let plan =
          Result.get_ok
            (Wild_rng_plan.decode
               (obj
                  {|{"species": "ekans", "location": "route_10", "tid": 12345,
                     "sid": 54321, "frame_model": "mgba",
                     "catch_mode": "phase2", "attempts": 3}|}))
        in
        let tgt = Result.get_ok (Wild_rng_plan.target plan) in
        let logs = ref [] in
        let steps =
          Wild_rng_steps.live_calibrated_game_steps
            ~open_stage:(Fun.const (Ok None))
            ~log:(fun s -> logs := s :: !logs)
            plan tgt
        in
        let pc = Option.get steps.policy_catch in
        let exception Stop_at_reset in
        let run_until_reset () =
          try
            Effect.Deep.try_with pc.find_encounter ()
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
        let attempt_lines =
          List.rev !logs
          |> List.filter (fun s ->
                 String.starts_with ~prefix:"Wild RNG (attempt " s)
        in
        let desc = Frlg_rng.Wild_target.describe tgt in
        let expected1 = Printf.sprintf "Wild RNG (attempt 1/3): %s." desc in
        let expected2 = Printf.sprintf "Wild RNG (attempt 2/3): %s." desc in
        Printf.sprintf "count=%d first=%b second=%b"
          (List.length attempt_lines)
          (List.nth_opt attempt_lines 0 = Some expected1)
          (List.nth_opt attempt_lines 1 = Some expected2))
      "count=2 first=true second=true";
  ]

let decisions =
  [
    case "a shiny catch passes"
      (decide ~capture_end:All_caught ~shiny:true ~party:5)
      "catch (party 5), summary 6: passes";
    case "a catch without the star fails"
      (decide ~capture_end:All_caught ~shiny:false ~party:4)
      "catch (party 4), summary 5: wild_rng_not_shiny";
    case "another species: out of attempts, no summary"
      (decide ~capture_end:Out_of_encounters ~shiny:true ~party:5)
      "catch (party 5): wild_rng_out_of_encounters";
    case "a full party fails before the reset"
      (decide ~capture_end:All_caught ~shiny:true ~party:6)
      ": wild_rng_party_full";
  ]

let method_decoding =
  let decode_method json () =
    match Wild_rng_plan.decode (obj json) with
    | Ok t ->
        Printf.sprintf "%s at %s (%s, %s, %s)" t.species t.location
          (Wild_rng_plan.encounter_method_to_string t.encounter_method)
          t.seeds t.frame_model
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  let rod_timings : Frlg_rng.Rng_timings.t =
    {
      seed_delay_ms = 33033;
      csf_delay_ms = 3348;
      recap_delay_ms = 1450;
      teachy_delay_ms = 0;
      ingame_delay_ms = 10129;
    }
  in
  let super_rod_blind () =
    Wild_rng_steps.blind_presses_for Wild_rng_plan.Super_rod rod_timings
    |> List.map command_text |> String.concat ", "
  in
  let super_rod_after_wait () =
    let rng_wait_ms = Wild_rng_steps.fishing_rng_wait_ms ~reset:3 in
    Wild_rng_steps.super_rod_presses ~rng_wait_ms rod_timings
    |> List.map command_text |> String.concat ", "
  in
  let rng_waits () =
    [ 0; 1; 20; 21; 22 ]
    |> List.map (fun reset ->
           string_of_int (Wild_rng_steps.fishing_rng_wait_ms ~reset))
    |> String.concat " "
  in
  let check_surf_target () =
    let args =
      obj
        {|{"method": "surf", "species": "psyduck", "location": "viridian_city",
           "tid": 12345, "sid": 54321}|}
    in
    match
      Result.bind (Wild_rng_plan.decode args) (fun p ->
          Result.map_error
            (Pokemon_engine.Failure.cause "target")
            (Wild_rng_plan.target p))
    with
    | Ok t -> t.encounter.species
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  let good_rod_blind () =
    Wild_rng_steps.blind_presses_for Wild_rng_plan.Good_rod rod_timings
    |> List.map command_text |> String.concat ", "
  in
  let check_good_rod_target frame_model () =
    let args =
      obj
        (Printf.sprintf
           {|{"method": "good_rod", "species": "krabby",
              "location": "pallet_town", "frame_model": %S,
              "advances": [1400, 4000], "tid": 12345, "sid": 54321}|}
           frame_model)
    in
    match
      Result.bind (Wild_rng_plan.decode args) (fun p ->
          Result.map_error
            (Pokemon_engine.Failure.cause "target")
            (Wild_rng_plan.target p))
    with
    | Ok t ->
        let m = Option.get (Wild_rng_plan.find_frame_model frame_model) in
        let fishing =
          Result.get_ok
            (Frlg_rng.Rng_timings.super_rod m ~seed_delay_ms:t.table_delay_ms
               ~advances:t.advance ~use_teachy_tv:false
               Frlg_rng.Rng_timings.no_calibrations)
        in
        Printf.sprintf "%s slot=%d fishing=%b" t.encounter.species
          t.encounter.slot (t.timings = fishing)
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  let check_good_rod_calibration () =
    let module C = Frlg_rng.Switch_rng_calibration in
    let entry =
      { C.empty_entry with boot_offset_ms = 10; seed_shift = 2 } |> fun e ->
      C.with_ingame_offset e Wild (-12) |> fun e ->
      C.with_ingame_offset e Super_rod 16
    in
    let plan =
      Result.get_ok
        (Wild_rng_plan.decode
           (obj
              {|{"method": "good_rod", "species": "krabby",
                 "location": "pallet_town", "tid": 1, "sid": 2}|}))
    in
    let cal = Wild_rng_plan.apply_calibration entry plan in
    Printf.sprintf "boot=%d seed=%d ingame=%d" cal.boot_offset_ms cal.seed_shift
      cal.ingame_offset
  in
  let check_good_rod_miss_search () =
    let plan =
      Result.get_ok
        (Wild_rng_plan.decode
           (obj
              {|{"method": "good_rod", "species": "krabby",
                 "location": "pallet_town", "tid": 12345, "sid": 54321}|}))
    in
    let slots = Result.get_ok (Wild_rng_plan.slots plan) in
    let tgt = Result.get_ok (Wild_rng_plan.target plan) in
    let miss_state =
      Frlg_rng.Rng_state.of_seed ~seed:tgt.seed ~advance:(tgt.advance + 4)
        Method1
    in
    let enc =
      Frlg_rng.Wild_encounter.pokemon_of_state miss_state slots ~super_rod:false
    in
    let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
    let bs = Option.get (Frlg_rng.Base_stats.find db enc.species) in
    let stats =
      Frlg_rng.Base_stats.compute_stats ~base:bs.base ~nature:enc.pokemon.nature
        ~ivs:enc.pokemon.ivs ~level:enc.level
    in
    let obs : Frlg_rng.Rng_miss_search.observation =
      {
        nature = Some enc.pokemon.nature;
        gender = Unknown;
        level = enc.level;
        stats = Some stats;
      }
    in
    let hits =
      Frlg_rng.Rng_miss_search.search_wild ~slots ~super_rod:false
        ~species:enc.species ~base_stats:bs ~delays:[| tgt.table_delay_ms |]
        ~seeds:[| tgt.seed |] ~target_seed_index:0 ~target_advance:tgt.advance
        ~advances_radius:20 obs
    in
    Printf.sprintf "slots=%d matched=%b" (Array.length slots)
      (List.exists
         (fun (h : Frlg_rng.Rng_miss_search.hit) ->
           h.seed = tgt.seed && h.advance = tgt.advance + 4)
         hits)
  in
  let check_super_rod_target () =
    let args =
      obj
        {|{"method": "super_rod", "species": "shellder",
           "location": "vermilion_city", "tid": 12345, "sid": 54321}|}
    in
    match
      Result.bind (Wild_rng_plan.decode args) (fun p ->
          Result.map_error
            (Pokemon_engine.Failure.cause "target")
            (Wild_rng_plan.target p))
    with
    | Ok t -> t.encounter.species
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  [
    case "surf method with default seeds and frame_model"
      (decode_method
         {|{"method": "surf", "species": "psyduck",
            "location": "viridian_city", "tid": 1, "sid": 2}|})
      "psyduck at viridian_city (surf, rng_seeds_mgba_sevii_save.json, mgba)";
    case "good_rod method with default seeds and frame_model"
      (decode_method
         {|{"method": "good_rod", "species": "krabby",
            "location": "pallet_town", "tid": 1, "sid": 2}|})
      "krabby at pallet_town (good_rod, rng_seeds_mgba_sevii_save.json, mgba)";
    case "super_rod method with default seeds and frame_model"
      (decode_method
         {|{"method": "super_rod", "species": "shellder",
            "location": "vermilion_city", "tid": 1, "sid": 2}|})
      "shellder at vermilion_city (super_rod, rng_seeds_mgba_sevii_save.json, \
       mgba)";
    case "invalid method rejected"
      (decode_method
         {|{"method": "old_rod", "species": "magikarp",
            "location": "vermilion_city", "tid": 1, "sid": 2}|})
      "bad_args: wild_rng: method is old_rod, not grass, surf, good_rod, or \
       super_rod";
    case "good_rod blind presses match registered fishing rod" good_rod_blind
      "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, Select 200/5929, \
       A 200/800";
    case "super_rod blind presses: cast with Select, A at the in-game wait"
      super_rod_blind
      "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, Select 200/5929, \
       A 200/800";
    case "super_rod presses after the fourth reset's 150 ms wait"
      super_rod_after_wait
      "wait 33033, A 3000/0, wait 348, A 50/1450, B 50/2450, wait 150, Select \
       200/5779, A 200/800";
    case "fishing waits cycle 0 to 1000 ms by 50, one per reset" rng_waits
      "0 50 1000 0 50";
    case "surf target search finds shiny psyduck in viridian_city"
      check_surf_target "psyduck";
    case
      "good_rod target search finds shiny krabby on mgba with fishing timings"
      (check_good_rod_target "mgba")
      "krabby slot=2 fishing=true";
    case
      "good_rod target search finds shiny krabby on switch with fishing timings"
      (check_good_rod_target "switch")
      "krabby slot=2 fishing=true";
    case "good_rod calibration uses the fishing (super_rod) in-game offset"
      check_good_rod_calibration "boot=10 seed=2 ingame=16";
    case "good_rod miss search matches a 3-slot pallet_town encounter"
      check_good_rod_miss_search "slots=3 matched=true";
    case "super_rod target search finds shiny shellder in vermilion_city"
      check_super_rod_target "shellder";
    case "exclude_targets skips parity-locked electabuzz 4ADF/1732"
      (fun () ->
        let plan =
          Result.get_ok
            (Wild_rng_plan.decode
               (obj
                  {|{"species": "electabuzz", "location": "power_plant",
                     "tid": 15287, "sid": 51290, "frame_model": "switch"}|}))
        in
        let first = Result.get_ok (Wild_rng_plan.target plan) in
        let next =
          Result.get_ok
            (Wild_rng_plan.target
               ~exclude_targets:[ (first.seed, first.advance) ]
               plan)
        in
        Printf.sprintf "first=%04X/%d switched=%b species=%s" first.seed
          first.advance
          (next.seed <> first.seed || next.advance <> first.advance)
          next.encounter.species)
      "first=4ADF/1732 switched=true species=electabuzz";
  ]

let format_counters_log history =
  history |> List.rev
  |> List.map (fun items ->
         items
         |> List.map (fun (c : Wire.Watch.counter) ->
                Printf.sprintf "%s=%s" c.label c.value)
         |> String.concat " ")
  |> String.concat " -> "

let wild_counters_policy ?(found = Fun.const true) ?intro_verdict ?foe_left
    ~catch_outcome ~shiny ~attempts ~party () =
  let emitted = ref [] in
  let walks = ref 0 in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          incr walks;
          found !walks);
      detect_shiny = Option.map (fun v () -> reading_of v) intro_verdict;
      on_miss = (fun ~party:_ -> None);
      leave_shiny = Fun.const foe_left;
      catch_battle = (fun ~shiny:_ -> catch_outcome);
      finish_catch = (fun _ -> true);
      hand_over = (fun _ -> failwith "no takeover expected");
    }
  in
  let game_steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "legacy catch should not run");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at = (fun _ -> if shiny then Star "ekans" else No_star None);
      log = ignore;
      show_counters = (fun items -> emitted := items :: !emitted);
    }
  in
  let plan =
    {
      (Result.get_ok (Wild_rng_plan.decode (obj plan_args))).capture with
      max_encounters = attempts;
    }
  in
  ignore (Wild_rng.run game_steps plan ~party : Wild_rng.result);
  format_counters_log !emitted

let wild_counters_legacy ~encounters ~capture_end ~shiny ~attempts ~party () =
  let emitted = ref [] in
  let game_steps : Wild_rng.game_steps =
    {
      catch =
        (fun _ ~party:_ -> { (capture_result capture_end) with encounters });
      policy_catch = None;
      keep_plain = false;
      summary_at = (fun _ -> if shiny then Star "ekans" else No_star None);
      log = ignore;
      show_counters = (fun items -> emitted := items :: !emitted);
    }
  in
  let plan =
    {
      (Result.get_ok (Wild_rng_plan.decode (obj plan_args))).capture with
      max_encounters = attempts;
    }
  in
  ignore (Wild_rng.run game_steps plan ~party : Wild_rng.result);
  format_counters_log !emitted

let watch_counters_cases =
  [
    case
      "policy shiny hit emits reset -> encounter -> catch -> summary -> shiny"
      (wild_counters_policy ~intro_verdict:Shiny
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~attempts:25
         ~party:5)
      "attempt=1/25 phase=reset -> attempt=1/25 phase=encounter -> \
       attempt=1/25 phase=catch -> attempt=1/25 phase=summary -> attempt=1/25 \
       phase=shiny";
    case "policy visual non-shiny miss retries with incremented attempt counter"
      (wild_counters_policy ~intro_verdict:Not_shiny
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~attempts:2 ~party:5)
      "attempt=1/2 phase=reset -> attempt=1/2 phase=encounter -> attempt=2/2 \
       phase=reset -> attempt=2/2 phase=encounter";
    case "policy shiny the hunt does not keep is a miss: no catch, next attempt"
      (wild_counters_policy ~intro_verdict:Shiny ~foe_left:(Skip "nidorino")
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~attempts:2 ~party:5)
      "attempt=1/2 phase=reset -> attempt=1/2 phase=encounter -> attempt=2/2 \
       phase=reset -> attempt=2/2 phase=encounter";
    case "policy without visual check emits reset -> catch -> summary -> shiny"
      (wild_counters_policy ~catch_outcome:(Caught caught_summary) ~shiny:true
         ~attempts:5 ~party:4)
      "attempt=1/5 phase=reset -> attempt=1/5 phase=catch -> attempt=1/5 \
       phase=summary -> attempt=1/5 phase=shiny";
    case "policy non-shiny summary stops at summary phase on single attempt"
      (wild_counters_policy ~intro_verdict:Unknown
         ~catch_outcome:(Caught caught_summary) ~shiny:false ~attempts:1
         ~party:5)
      "attempt=1/1 phase=reset -> attempt=1/1 phase=encounter -> attempt=1/1 \
       phase=catch -> attempt=1/1 phase=summary";
    case "policy no encounter twice in a row ends the run"
      (wild_counters_policy ~found:(Fun.const false) ~intro_verdict:Shiny
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~attempts:5 ~party:5)
      "attempt=1/5 phase=reset -> attempt=2/5 phase=reset";
    case "policy no encounter once is a missed attempt: the next walks again"
      (wild_counters_policy
         ~found:(fun walk -> walk > 1)
         ~catch_outcome:(Caught caught_summary) ~shiny:true ~attempts:5 ~party:5)
      "attempt=1/5 phase=reset -> attempt=2/5 phase=reset -> attempt=2/5 \
       phase=catch -> attempt=2/5 phase=summary -> attempt=2/5 phase=shiny";
    case "legacy shiny catch reports attempt count through summary and shiny"
      (wild_counters_legacy ~encounters:3 ~capture_end:All_caught ~shiny:true
         ~attempts:25 ~party:5)
      "attempt=1/25 phase=reset -> attempt=3/25 phase=summary -> attempt=3/25 \
       phase=shiny";
    case "legacy non-shiny catch stops at summary on single attempt"
      (wild_counters_legacy ~encounters:1 ~capture_end:All_caught ~shiny:false
         ~attempts:1 ~party:5)
      "attempt=1/1 phase=reset -> attempt=1/1 phase=summary";
    case "full party emits no counters"
      (wild_counters_legacy ~encounters:1 ~capture_end:All_caught ~shiny:true
         ~attempts:5 ~party:6)
      "";
  ]

(* A wild miss's calibration catch: up to 10 balls, after the lead's Spore
   (its user never healing) or, with the balls-only opening, from the first
   turn; a Gyarados (catch rate 45) is left uncaught either way. *)
let calibration_catch_cases =
  let show ?opening species =
    match
      Wild_calibration_catch.policy ?opening ~log:ignore ~ball:"luxury-ball"
        ~species:(fun () -> species)
        ()
    with
    | None -> "uncaught"
    | Some (p : Pokemon_catch.Catch_state.policy) ->
        let floor =
          match p.status_setter with
          | Some r -> Printf.sprintf "%.1f" r.hp_floor
          | None -> "no spore"
        in
        Printf.sprintf "caught, spore floor %s" floor
  in
  [
    case "calibration catch, balls only: staryu"
      (fun () -> show ~opening:Balls_only (Some "staryu"))
      "caught, spore floor no spore";
    case "calibration catch: shellder"
      (fun () -> show (Some "shellder"))
      "caught, spore floor 0.0";
    case "calibration catch: gyarados"
      (fun () -> show (Some "gyarados"))
      "uncaught";
    case "calibration catch: species unread"
      (fun () -> show None)
      "caught, spore floor 0.0";
  ]

(* A shiny's frames, kept for good in the run folder
   (Rng_calibrated_steps.keep_shiny_frame): at a shiny battle intro's verdict,
   and on the Summary's star, read on a scripted party (Scripted_party: its
   Squirtle captures show the star). The frames saved, then the "Kept the
   shiny's frame" lines logged; other log lines are not this test's business. *)
module S = Frlg_overworld_fixtures.Scripted_screen
module Party = Frlg_overworld_fixtures.Scripted_party

let with_saves f =
  let saved = ref [] in
  Effect.Deep.match_with f ()
    {
      retc = (fun () -> List.rev !saved);
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          match eff with
          | Effects.Save_frame path ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  saved := path :: !saved;
                  Effect.Deep.continue k 1)
          | _ -> None);
    }

let kept_frames ?(folder = true) body () =
  let logs = ref [] in
  let log line = logs := line :: !logs in
  let run () =
    if folder then Effects.with_run_folder "run" (body ~log) else body ~log ()
  in
  let saved = with_saves run in
  (* Paths as on Unix, so the expectations hold on Windows too. *)
  let unix_path line =
    String.concat "/" (String.split_on_char Filename.dir_sep.[0] line)
  in
  let kept_line line =
    String.starts_with ~prefix:"Kept the shiny's frame" line
  in
  let kept_lines = List.filter kept_line (List.rev !logs) in
  String.concat "; " (List.map unix_path (saved @ kept_lines))

let intro verdict ~log () =
  ignore
    (Rng_calibrated_steps.keep_if_shiny ~log ~species:"shellder"
       (reading_of verdict)
      : Frlg_readers.Shiny_encounter_reader.reading)

let summary_star ~log () =
  let screen = S.create ~react:(Party.react [ Party.member "SQUIRTLE" 5 ]) () in
  S.run screen (fun () ->
      ignore
        (Wild_rng_steps.shiny_at ~log ~species:"squirtle" 1 : string option))

(* Slot 1's summary, a shiny [shown] (the info page's name) for a [target]
   plan: what {!Wild_rng_steps.shiny_at} said and the lines it logged. *)
let summary_of ~shown ~target () =
  let screen = S.create ~react:(Party.react [ Party.member shown 5 ]) () in
  let logs = ref [] and caught = ref None in
  let log line = logs := line :: !logs in
  ignore
    (S.run screen (fun () ->
         caught := Wild_rng_steps.shiny_at ~log ~species:target 1));
  (Option.value !caught ~default:"none", List.rev !logs)

let summary_caught ~shown ~target () = fst (summary_of ~shown ~target ())

let summary_caught_line ~shown ~target () =
  snd (summary_of ~shown ~target ())
  |> List.filter (String.starts_with ~prefix:"Wild RNG: caught")
  |> String.concat "; "

let other_species_star ~log () =
  let screen = S.create ~react:(Party.react [ Party.member "MEOWTH" 43 ]) () in
  S.run screen (fun () ->
      ignore (Wild_rng_steps.shiny_at ~log ~species:"cubone" 1 : string option))

let shiny_frame_cases =
  [
    case "another species' star: the frame named for it"
      (kept_frames other_species_star)
      "run/kept-shiny-meowth-summary-1.png; Kept the shiny's frame: \
       run/kept-shiny-meowth-summary-1.png";
    case "another species' star: shiny_at names it"
      (summary_caught ~shown:"MEOWTH" ~target:"cubone")
      "meowth";
    case "another species' star: the log names both"
      (summary_caught_line ~shown:"MEOWTH" ~target:"cubone")
      "Wild RNG: caught a shiny meowth, not the target cubone.";
    case "the target's star: shiny_at names the target"
      (summary_caught ~shown:"CUBONE" ~target:"cubone")
      "cubone";
    case "the target's star: no other-species line"
      (summary_caught_line ~shown:"CUBONE" ~target:"cubone")
      "";
    case "a shiny intro: its frame kept"
      (kept_frames (intro Frlg_readers.Shiny_encounter_reader.Shiny))
      "run/kept-shiny-shellder-encounter-1.png; Kept the shiny's frame: \
       run/kept-shiny-shellder-encounter-1.png";
    case "a plain intro: none"
      (kept_frames (intro Frlg_readers.Shiny_encounter_reader.Not_shiny))
      "";
    case "no run folder: none"
      (kept_frames ~folder:false
         (intro Frlg_readers.Shiny_encounter_reader.Shiny))
      "";
    case "the Summary's star: its frame kept" (kept_frames summary_star)
      "run/kept-shiny-squirtle-summary-1.png; Kept the shiny's frame: \
       run/kept-shiny-squirtle-summary-1.png";
  ]

(* A Phase 1 catch's Bag medicines, status cures and revives: the steps count
   each name once. *)
let first_of_each names =
  List.fold_left
    (fun kept n -> if List.mem n kept then kept else kept @ [ n ])
    [] names

let medicine_decoding =
  let decode extra () =
    let json =
      {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
         "seeds": "x.json", "catch_mode": "phase1", "ball": "luxury-ball"|}
      ^ extra ^ "}"
    in
    match Wild_rng_plan.decode (obj json) with
    | Ok { catch_mode = Catch_policy { policy; config }; _ } ->
        String.concat "+" policy.medicines
        ^ " / "
        ^ String.concat "+" policy.status_cures
        ^ " / "
        ^ String.concat "+" policy.revives
        ^
        if
          config.medicines
          = first_of_each
              (policy.medicines @ policy.status_cures @ policy.revives)
        then ""
        else " (steps differ)"
    | Ok _ -> "not a policy"
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  [
    case "phase1 heals with Full Restore, then Max Potion, by default"
      (decode "")
      "full-restore+max-potion / parlyz-heal+awakening+full-heal+full-restore \
       / max-revive+revive";
    case "phase1 medicines as the plan lists them"
      (decode {|, "medicines": ["hyper-potion"]|})
      "hyper-potion / parlyz-heal+awakening+full-heal+full-restore / \
       max-revive+revive";
    case "phase1 medicines [] heals not at all"
      (decode {|, "medicines": []|})
      " / parlyz-heal+awakening+full-heal+full-restore / max-revive+revive";
    case "phase1 revives as the plan lists them"
      (decode {|, "revives": ["revive"]|})
      "full-restore+max-potion / parlyz-heal+awakening+full-heal+full-restore \
       / revive";
    case "phase1 revives: both slugs are Items-pocket items"
      (decode {|, "revives": ["revive", "max-revive"]|})
      "full-restore+max-potion / parlyz-heal+awakening+full-heal+full-restore \
       / revive+max-revive";
    case "phase1 revives [] revives no one"
      (decode {|, "revives": []|})
      "full-restore+max-potion / parlyz-heal+awakening+full-heal+full-restore \
       / ";
    case "phase1 status cures as the plan lists them"
      (decode {|, "status_cures": ["full-heal"]|})
      "full-restore+max-potion / full-heal / max-revive+revive";
    case "phase1 status cures: the default's slugs are Items-pocket items"
      (decode
         {|, "status_cures": ["parlyz-heal", "awakening", "full-heal", "full-restore"]|})
      "full-restore+max-potion / parlyz-heal+awakening+full-heal+full-restore \
       / max-revive+revive";
    case "phase1 status_cures [] cures nothing"
      (decode {|, "status_cures": []|})
      "full-restore+max-potion /  / max-revive+revive";
    case "a status cure that is no Items-pocket item"
      (decode {|, "status_cures": ["ultra-ball"]|})
      "bad_args: wild_rng: status_cures: ultra-ball is no Items-pocket item";
    case "a revive that is no Items-pocket item"
      (decode {|, "revives": ["ultra-ball"]|})
      "bad_args: wild_rng: revives: ultra-ball is no Items-pocket item";
    case "a medicine that is no Items-pocket item"
      (decode {|, "medicines": ["ultra-ball"]|})
      "bad_args: wild_rng: medicines: ultra-ball is no Items-pocket item";
  ]

let version_slots_cases =
  let has_species ?options ~meth ~location ~species extra () =
    let json =
      Printf.sprintf
        {|{"method": %S, "species": %S, "location": %S, "tid": 1, "sid": 2,
           "seeds": "x.json"%s}|}
        meth species location extra
    in
    match Wild_rng_plan.decode ?options (obj json) with
    | Error c -> Pokemon_engine.Failure.cause_to_string c
    | Ok plan -> (
        match Wild_rng_plan.slots plan with
        | Error e -> "slots error: " ^ e
        | Ok slots ->
            let found =
              Array.exists
                (fun (s : Frlg_rng.Wild_encounter.slot) -> s.species = species)
                slots
            in
            Printf.sprintf "%s:%b" plan.version found)
  in
  [
    case "LeafGreen plan loads sneasel in icefall_cave_1f"
      (has_species ~meth:"grass" ~location:"icefall_cave_1f" ~species:"sneasel"
         {|, "version": "leafgreen"|})
      "leafgreen:true";
    case "FireRed default has no sneasel in icefall_cave_1f"
      (has_species ~meth:"grass" ~location:"icefall_cave_1f" ~species:"sneasel"
         "")
      "firered:false";
    case "LeafGreen plan loads marill in ruin_valley"
      (has_species ~meth:"grass" ~location:"ruin_valley" ~species:"marill"
         {|, "version": "leafgreen"|})
      "leafgreen:true";
    case "FireRed good_rod loads krabby in pallet_town (3 slots)"
      (has_species ~meth:"good_rod" ~location:"pallet_town" ~species:"krabby" "")
      "firered:true";
    case "FireRed super_rod has no krabby in pallet_town"
      (has_species ~meth:"super_rod" ~location:"pallet_town" ~species:"krabby"
         "")
      "firered:false";
    case "LeafGreen plan loads remoraid on water_path super_rod"
      (has_species ~meth:"super_rod" ~location:"water_path" ~species:"remoraid"
         {|, "version": "leafgreen"|})
      "leafgreen:true";
    case "--options game=leafgreen selects LeafGreen when plan omits version"
      (has_species
         ~options:(options_of [ ("game", "leafgreen") ])
         ~meth:"grass" ~location:"icefall_cave_1f" ~species:"sneasel" "")
      "leafgreen:true";
    case "plan version=leafgreen wins over default --options game=firered"
      (has_species ~options:(options_of []) ~meth:"grass"
         ~location:"ruin_valley" ~species:"marill" {|, "version": "leafgreen"|})
      "leafgreen:true";
    case "invalid version is rejected"
      (has_species ~meth:"grass" ~location:"ruin_valley" ~species:"marill"
         {|, "version": "emerald"|})
      "bad_args: wild_rng: version is emerald, not firered or leafgreen";
  ]

(* A policy catch whose summary shows [summary], on the
   ekans plan; the run's result. *)
let caught_with summary =
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter = (fun () -> true);
      detect_shiny = None;
      on_miss = (fun ~party:_ -> None);
      leave_shiny = Fun.const None;
      catch_battle = (fun ~shiny:_ -> Caught caught_summary);
      finish_catch = (fun _ -> true);
      hand_over = ignore;
    }
  in
  let game_steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "legacy catch should not run");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at = (fun _ -> summary);
      log = ignore;
      show_counters = ignore;
    }
  in
  let plan =
    {
      (Result.get_ok (Wild_rng_plan.decode (obj plan_args))).capture with
      max_encounters = 1;
    }
  in
  (plan, Wild_rng.run game_steps plan ~party:5)

let caught_instead summary () =
  let plan, r = caught_with summary in
  Option.value (Wild_rng.caught_instead plan r) ~default:"none"

let party_after summary () =
  let _, r = caught_with summary in
  Option.fold ~none:"none"
    ~some:(fun c ->
      String.concat ","
        (Party_roster.to_list (Capture.party_after (Party_roster.of_list []) c)))
    r.capture

let caught_instead_cases =
  [
    case "a shiny meowth for the ekans plan: caught instead"
      (caught_instead (Star "meowth"))
      "meowth";
    case "a shiny meowth for the ekans plan: the party has the meowth"
      (party_after (Star "meowth"))
      "meowth";
    case "a shiny ekans: nothing caught instead"
      (caught_instead (Star "ekans"))
      "none";
    case "no star: nothing caught instead"
      (caught_instead (No_star None))
      "none";
  ]

let () =
  Table_test.run "wild_rng"
    (decoding @ keep_plain_decoding @ calibration_catch_decoding
   @ policy_decoding @ medicine_decoding @ method_decoding @ version_slots_cases
   @ presses @ decisions @ policy_decisions @ watch_counters_cases
   @ calibration_catch_cases @ shiny_frame_cases @ caught_instead_cases)

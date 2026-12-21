(* Scripted Workflow A unit tests for Bdsp_static_rng.

   The fake game_steps record stands in for the live Switch console: it returns
   synthetic pedestal seeds, in-chamber anchors, trigger outcomes, and shiny
   battle readings while recording every phase transition and soft-reset call. *)

open Bdsp_static_rng
module Opts = Static_rng_options
module WF = Static_rng_workflow
module E = Bdsp_rng.Static_encounter
module R = Bdsp_readers.Shiny_encounter_reader
module X = Bdsp_rng.Xorshift128

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check_eq label ~expected ~actual = if expected <> actual then fail label

let dummy_state : X.state =
  { s0 = 0xe542bd86; s1 = 0x6ba2844b; s2 = 0x71f1cfa2; s3 = 0x9185f7bb }

let dummy_seed : Pedestal_seed_finder.outcome =
  {
    state = dummy_state;
    events = 45;
    anchor_time_ms = 40_000.0;
    anchor_advance = 45;
    tick_seconds = 1.0198;
    elapsed_seconds = 250.0;
  }

let dummy_anchor : Bdsp_blink_rng.In_chamber_reidentifier.anchor =
  {
    base_state = dummy_state;
    anchor_time_ms = 50_000.0;
    advances_to_first_blink = 575;
    advances_to_last_blink = 650;
    next_pokemon_blink_min_seconds = 0.0;
    next_pokemon_blink_max_seconds = 0.42;
    fitted_tick_seconds = 1.015;
    gaps = [];
  }

let dummy_hit ~shiny : E.hit =
  {
    advances = 780;
    state = dummy_state;
    pokemon =
      {
        ec = 1;
        pid = 2;
        shiny;
        ivs =
          {
            hp = 31;
            attack = 0;
            defense = 31;
            spatk = 31;
            spdef = 31;
            speed = 31;
          };
        ability = 0;
        gender = Genderless;
        nature = 15;
        level = 70;
        height = 128;
        weight = 128;
      };
  }

let dummy_trigger_outcome ~shiny : Bdsp_blink_rng.Static_rng_trigger.outcome =
  let hit = dummy_hit ~shiny in
  {
    plan =
      {
        hit;
        timeline_start_advance = 660;
        schedule =
          {
            span = 120;
            confirm_seconds = 5.2;
            events_before_confirm = 36;
            gap_margin_seconds = 0.5;
          };
        open_t_ms = 55_000.0;
        confirm_t_ms = 60_200.0;
        model = Bdsp_blink_rng.Static_trigger_model.Reset;
        confirm_counts = None;
      };
    batch_done = { batch_id = "b1"; seq = 1; t_ms = 60_250.0 };
  }

let shiny_reading : R.reading =
  {
    verdict = R.Shiny;
    wild_animation_ms = Some 3900.;
    your_animation_ms = Some 1800.;
    phase = R.Post_entry;
  }

let non_shiny_reading : R.reading =
  {
    verdict = R.Not_shiny;
    wild_animation_ms = Some 544.;
    your_animation_ms = Some 1800.;
    phase = R.Post_entry;
  }

let dummy_quiet_anchor ~npcs : Bdsp_blink_rng.Static_rng_trigger.quiet_anchor =
  {
    base_state = dummy_state;
    anchor_time_ms = 45_000.0;
    anchor_advance = 220;
    fitted_tick_seconds = 1.018;
    npcs;
  }

let make_fake_steps ~readings ~resets ~captured_delay_ms () : WF.game_steps =
  let queue = ref readings in
  {
    log = (fun _ -> ());
    show_counters = (fun _ -> ());
    freeze_player = (fun () -> ());
    ready_eye = (fun _ -> Ok ());
    recover_pedestal_seed = (fun ~timeout_s:_ -> Ok dummy_seed);
    enter_chamber = (fun () -> Ok ());
    walk_in = (fun () -> Ok ());
    reidentify_quiet_0pk =
      (fun ~base_state:_ ~npcs -> Ok (dummy_quiet_anchor ~npcs));
    reidentify_in_chamber = (fun ~base_state:_ -> Ok dummy_anchor);
    trigger_encounter =
      (fun ~on_phase:_ cfg _anchor ->
        captured_delay_ms := Some cfg.aim_offset_ms;
        Ok (dummy_trigger_outcome ~shiny:E.Star));
    detect_shiny =
      (fun () ->
        match !queue with
        | [] -> non_shiny_reading
        | hd :: tl ->
            queue := tl;
            hd);
    soft_reset_to_pedestal =
      (fun () ->
        incr resets;
        Ok ());
  }

let default_opts () =
  match Opts.of_run_options Run_options.none with
  | Ok opts -> opts
  | Error e -> fail ("default options failed: " ^ e)

let test_precheck_skips_chamber_when_no_early_shiny () =
  let resets = ref 0 in
  let entered = ref 0 in
  let delay = ref None in
  let opts = { (default_opts ()) with shiny = Opts.Square; max_attempts = 1 } in
  let base =
    make_fake_steps ~readings:[ shiny_reading ] ~resets ~captured_delay_ms:delay
      ()
  in
  let empty_seed =
    { dummy_seed with state = { s0 = 1; s1 = 1; s2 = 1; s3 = 1 } }
  in
  let steps =
    {
      base with
      recover_pedestal_seed = (fun ~timeout_s:_ -> Ok empty_seed);
      enter_chamber =
        (fun () ->
          incr entered;
          Ok ());
    }
  in
  let outcome = WF.run ~steps opts in
  check_eq "chamber never entered on seed with no early shiny" ~expected:0
    ~actual:!entered;
  match outcome with
  | WF.Exhausted { attempts = 1; _ } -> ()
  | _ -> fail "expected pre-chamber rejection to exhaust after 1 attempt"

let string_contains ~sub s =
  let sub_len = String.length sub in
  let s_len = String.length s in
  let rec loop i =
    if i + sub_len > s_len then false
    else if String.sub s i sub_len = sub then true
    else loop (i + 1)
  in
  loop 0

(* The dummy seed's first matching shiny in the pre-check window. *)
let first_precheck_hit (opts : Opts.t) =
  let searcher =
    E.searcher dummy_state opts.target.template ~tsv:0 ~synchronize_nature:None
  in
  match
    E.scan ~stop_at_first:true searcher ~min_advances:400 ~max_advances:3500
      ~accept:(Opts.accept_pokemon opts.shiny)
  with
  | hit :: _ -> hit.advances
  | [] -> fail "dummy seed has no shiny in the pre-check window"

(* A seed whose first matching shiny lies past max_advance is rejected at the
   pre-check: no slate, a soft reset, and the reason names the cap. A cap at
   that shiny lets the attempt into the chamber and passes the cap on to the
   in-chamber search. *)
let test_precheck_rejects_past_max_advance () =
  let base_opts = { (default_opts ()) with max_attempts = 2 } in
  let first = first_precheck_hit base_opts in
  let run_capped max_advance =
    let resets = ref 0 and entered = ref 0 and cap = ref None in
    let base =
      make_fake_steps ~readings:[ shiny_reading ] ~resets
        ~captured_delay_ms:(ref None) ()
    in
    let steps =
      {
        base with
        enter_chamber =
          (fun () ->
            incr entered;
            Ok ());
        trigger_encounter =
          (fun ~on_phase cfg anchor ->
            cap := cfg.search.max_target_advance;
            base.trigger_encounter ~on_phase cfg anchor);
      }
    in
    let outcome = WF.run ~steps { base_opts with max_advance } in
    (outcome, !resets, !entered, !cap)
  in
  (match run_capped (first - 1) with
  | WF.Exhausted { attempts = 2; last_reason }, 1, 0, None ->
      check_eq "reject reason shows the capped window" ~expected:true
        ~actual:
          (string_contains
             ~sub:(Printf.sprintf "adv=[400..%d]" (first - 1))
             last_reason)
  | _ -> fail "expected a seed past max_advance to be rejected and reset");
  match run_capped first with
  | WF.Shiny_found _, 0, 1, Some cap ->
      check_eq "max_advance passed to the trigger search" ~expected:first
        ~actual:cap
  | _ -> fail "expected a seed at max_advance to enter the chamber"

let test_shiny_hit_attempt_one () =
  let resets = ref 0 in
  let delay = ref None in
  let logs = ref [] in
  let opts = { (default_opts ()) with delay_ms = 250 } in
  let base =
    make_fake_steps ~readings:[ shiny_reading ] ~resets ~captured_delay_ms:delay
      ()
  in
  let steps = { base with log = (fun line -> logs := line :: !logs) } in
  let outcome = WF.run ~steps opts in
  let expected =
    WF.Shiny_found
      { attempt = 1; hit = dummy_hit ~shiny:E.Star; reading = shiny_reading }
  in
  check_eq "shiny found on attempt 1" ~expected ~actual:outcome;
  check_eq "no soft reset after shiny hit" ~expected:0 ~actual:!resets;
  check_eq "delay_ms forwarded" ~expected:(Some 250.0) ~actual:!delay;
  let all_logs = String.concat "\n" (List.rev !logs) in
  check_eq "logs pk_phase on anchor lock" ~expected:true
    ~actual:(string_contains ~sub:"pk_phase=[0.00..0.42]s" all_logs);
  check_eq "logs margin on trigger" ~expected:true
    ~actual:(string_contains ~sub:"margin=0.50s" all_logs);
  check_eq "logs confirm batch elapsed on trigger" ~expected:true
    ~actual:(string_contains ~sub:"confirm_batch_elapsed=50ms" all_logs)

let test_standing_at_encounter_routes () =
  let run_target id =
    let resets = ref 0 in
    let entered = ref 0 in
    let walked = ref 0 in
    let reid_1pk = ref 0 in
    let reid_0pk_npcs = ref None in
    let seen_cfg = ref None in
    let seen_anchor = ref None in
    let target = Option.get (Bdsp_rng.Static_targets.find id) in
    let opts = { (default_opts ()) with target } in
    let base =
      make_fake_steps ~readings:[ shiny_reading ] ~resets
        ~captured_delay_ms:(ref None) ()
    in
    let steps =
      {
        base with
        enter_chamber =
          (fun () ->
            incr entered;
            Ok ());
        walk_in =
          (fun () ->
            incr walked;
            Ok ());
        reidentify_quiet_0pk =
          (fun ~base_state:_ ~npcs ->
            reid_0pk_npcs := Some npcs;
            Ok (dummy_quiet_anchor ~npcs));
        reidentify_in_chamber =
          (fun ~base_state:_ ->
            incr reid_1pk;
            Ok dummy_anchor);
        trigger_encounter =
          (fun ~on_phase cfg anchor ->
            seen_cfg := Some cfg;
            seen_anchor := Some anchor;
            base.trigger_encounter ~on_phase cfg anchor);
      }
    in
    let outcome = WF.run ~steps opts in
    ( outcome,
      !entered,
      !walked,
      !reid_1pk,
      !reid_0pk_npcs,
      !seen_cfg,
      !seen_anchor )
  in
  let expected =
    WF.Shiny_found
      { attempt = 1; hit = dummy_hit ~shiny:E.Star; reading = shiny_reading }
  in
  (* Dialga: quiet 0PK seed -> Quiet_0pk anchor (no fake model phase), per-target
     white_delay=2.0 and opening_advances=2. *)
  let out, ent, wlk, r1, r0, cfg, anc = run_target "dialga" in
  check_eq "dialga shiny on attempt 1" ~expected ~actual:out;
  check_eq "dialga skips enter_chamber" ~expected:0 ~actual:ent;
  check_eq "dialga defers walk_in to trigger" ~expected:0 ~actual:wlk;
  check_eq "dialga skips 1PK reidentify" ~expected:0 ~actual:r1;
  check_eq "dialga skips 0PK doorway reidentify" ~expected:None ~actual:r0;
  (match (cfg, anc) with
  | Some c, Some (Bdsp_blink_rng.Static_rng_trigger.Quiet_0pk q) ->
      check_eq "dialga white_delay_seconds=2.0" ~expected:2.0
        ~actual:c.white_delay_seconds;
      check_eq "dialga opening_advances=2" ~expected:2
        ~actual:c.opening_advances;
      check_eq "dialga quiet npcs=1" ~expected:1 ~actual:q.npcs
  | _ -> fail "dialga expected Quiet_0pk anchor");
  (* Heatran: quiet 0PK seed -> walk_in -> doorway 0PK reidentify (npcs=17). *)
  let _, ent, wlk, r1, r0, _, anc = run_target "heatran" in
  check_eq "heatran skips enter_chamber" ~expected:0 ~actual:ent;
  check_eq "heatran walks to doorway" ~expected:1 ~actual:wlk;
  check_eq "heatran skips 1PK reidentify" ~expected:0 ~actual:r1;
  check_eq "heatran doorway reidentify npcs=17" ~expected:(Some 17) ~actual:r0;
  (match anc with
  | Some (Bdsp_blink_rng.Static_rng_trigger.Quiet_0pk q) ->
      check_eq "heatran anchor npcs=17" ~expected:17 ~actual:q.npcs
  | _ -> fail "heatran expected Quiet_0pk doorway anchor");
  (* Darkrai: quiet 0PK seed -> walk_in -> 1PK reidentify -> Chamber_1pk. *)
  let _, ent, wlk, r1, r0, _, anc = run_target "darkrai" in
  check_eq "darkrai skips enter_chamber" ~expected:0 ~actual:ent;
  check_eq "darkrai walks in" ~expected:1 ~actual:wlk;
  check_eq "darkrai runs 1PK reidentify" ~expected:1 ~actual:r1;
  check_eq "darkrai skips 0PK doorway reidentify" ~expected:None ~actual:r0;
  (match anc with
  | Some (Bdsp_blink_rng.Static_rng_trigger.Chamber_1pk _) -> ()
  | _ -> fail "darkrai expected Chamber_1pk anchor");
  (* Rotom: direct 0PK with delay 89. *)
  let _, ent, wlk, r1, _, cfg, anc = run_target "rotom" in
  check_eq "rotom skips enter_chamber" ~expected:0 ~actual:ent;
  check_eq "rotom skips walk_in" ~expected:0 ~actual:wlk;
  check_eq "rotom skips 1PK reidentify" ~expected:0 ~actual:r1;
  match (cfg, anc) with
  | Some c, Some (Bdsp_blink_rng.Static_rng_trigger.Quiet_0pk _) ->
      check_eq "rotom advances_after_accept=89" ~expected:89
        ~actual:c.target.advances_after_accept
  | _ -> fail "rotom expected Quiet_0pk anchor"

let test_retry_then_shiny_attempt_two () =
  let resets = ref 0 in
  let delay = ref None in
  let opts = { (default_opts ()) with max_attempts = 3 } in
  let steps =
    make_fake_steps
      ~readings:[ non_shiny_reading; shiny_reading ]
      ~resets ~captured_delay_ms:delay ()
  in
  let outcome = WF.run ~steps opts in
  let expected =
    WF.Shiny_found
      { attempt = 2; hit = dummy_hit ~shiny:E.Star; reading = shiny_reading }
  in
  check_eq "shiny found on attempt 2" ~expected ~actual:outcome;
  check_eq "exactly one soft reset before attempt 2" ~expected:1 ~actual:!resets

let test_non_shiny_parks_for_calibration () =
  let resets = ref 0 and logs = ref [] in
  let base =
    make_fake_steps ~readings:[ non_shiny_reading ] ~resets
      ~captured_delay_ms:(ref None) ()
  in
  let steps = { base with log = (fun line -> logs := line :: !logs) } in
  let opts = { (default_opts ()) with shiny = Opts.Include_non_shiny } in
  let outcome = WF.run ~steps opts in
  let advance = (dummy_hit ~shiny:E.Star).advances in
  let expected =
    WF.Calibration_battle { attempt = 1; advance; reading = non_shiny_reading }
  in
  check_eq "park non-shiny battle for calibration" ~expected ~actual:outcome;
  check_eq "preserve calibration battle" ~expected:0 ~actual:!resets;
  check_eq "logs the aimed advance as a calibration candidate" ~expected:true
    ~actual:(List.exists (string_contains ~sub:"(+0)") !logs)

let test_exhausted_max_attempts () =
  let resets = ref 0 in
  let delay = ref None in
  let opts = { (default_opts ()) with max_attempts = 2 } in
  let steps =
    make_fake_steps
      ~readings:[ non_shiny_reading; non_shiny_reading ]
      ~resets ~captured_delay_ms:delay ()
  in
  let outcome = WF.run ~steps opts in
  let expected =
    WF.Exhausted
      {
        attempts = 2;
        last_reason =
          "battle detector: verdict=not_shiny wild=544ms your=1800ms";
      }
  in
  check_eq "exhausted after 2 attempts" ~expected ~actual:outcome;
  check_eq "one soft reset between attempts 1 and 2" ~expected:1 ~actual:!resets

let test_invalid_options_rejected () =
  let decls : Run_options.declared list =
    [
      {
        key = "target";
        value = Run_options.Text;
        presence = Run_options.Optional;
        doc = "target";
      };
      {
        key = "shiny";
        value = Run_options.Text;
        presence = Run_options.Optional;
        doc = "shiny";
      };
      {
        key = "trigger_model";
        value = Run_options.Text;
        presence = Run_options.Optional;
        doc = "trigger_model";
      };
    ]
  in
  let check_err label pairs =
    match Run_options.check decls pairs with
    | Error e -> fail ("unexpected Run_options error: " ^ e)
    | Ok ro -> (
        match Opts.of_run_options ro with
        | Ok _ -> fail ("expected error for " ^ label)
        | Error _ -> ())
  in
  check_err "unknown target" [ ("target", "mew") ];
  check_err "unknown shiny filter" [ ("shiny", "ultra") ];
  check_err "legacy shiny=all rejected" [ ("shiny", "all") ];
  check_err "unknown trigger model" [ ("trigger_model", "fresh") ];
  (match Run_options.check decls [ ("trigger_model", "continuous") ] with
  | Error e -> fail ("unexpected Run_options error: " ^ e)
  | Ok ro -> (
      match Opts.of_run_options ro with
      | Ok cfg ->
          check_eq "trigger_model=continuous decoded"
            ~expected:Bdsp_blink_rng.Static_trigger_model.Continuous
            ~actual:cfg.trigger_model
      | Error e -> fail ("expected trigger_model=continuous: " ^ e)));
  check_eq "trigger_model defaults to reset"
    ~expected:Bdsp_blink_rng.Static_trigger_model.Reset
    ~actual:(default_opts ()).trigger_model;
  match Run_options.check decls [ ("shiny", "include_non_shiny") ] with
  | Error e -> fail ("unexpected Run_options error: " ^ e)
  | Ok ro -> (
      match Opts.of_run_options ro with
      | Ok cfg ->
          check_eq "shiny=include_non_shiny decoded"
            ~expected:Opts.Include_non_shiny ~actual:cfg.shiny
      | Error e -> fail ("expected include_non_shiny to succeed: " ^ e))

let test_confirm_models_line () =
  let opts = default_opts () in
  let plan = (dummy_trigger_outcome ~shiny:E.Star).plan in
  check_eq "no line without counts" ~expected:None
    ~actual:(Trigger_report.confirm_models opts plan);
  let counts : Bdsp_blink_rng.Static_trigger_model.confirm_counts =
    { reset = 700; chamber_low = 699; chamber_high = 700 }
  in
  check_eq "both models' counts and encounters"
    ~expected:
      (Some
         "Confirm models (aimed reset): adv_at_confirm reset=700 (encounter \
          784), continuous=699..700 (encounter 784..785); target adv=780")
    ~actual:
      (Trigger_report.confirm_models opts
         { plan with confirm_counts = Some counts })

let test_watch_counters_and_countdown () =
  check_eq "countdown 0ms" ~expected:"0:00" ~actual:(WF.format_countdown_ms 0);
  check_eq "countdown negative clamped" ~expected:"0:00"
    ~actual:(WF.format_countdown_ms (-500));
  check_eq "countdown rounds up partial second" ~expected:"0:01"
    ~actual:(WF.format_countdown_ms 500);
  check_eq "countdown minutes" ~expected:"24:15"
    ~actual:(WF.format_countdown_ms 1_455_000);
  check_eq "countdown hours" ~expected:"1:01:05"
    ~actual:(WF.format_countdown_ms 3_665_000);
  let target = WF.format_target (dummy_hit ~shiny:E.Star) in
  check_eq "format_target" ~expected:"Star Shiny Modest" ~actual:target;
  let resets = ref 0 in
  let delay = ref None in
  let history = ref [] in
  let opts = { (default_opts ()) with max_attempts = 5 } in
  let base =
    make_fake_steps ~readings:[ shiny_reading ] ~resets ~captured_delay_ms:delay
      ()
  in
  let until_ms = 1_800_000_060_000 in
  let steps =
    {
      base with
      show_counters = (fun items -> history := items :: !history);
      trigger_encounter =
        (fun ~on_phase cfg anchor ->
          on_phase ~phase:"Waiting (adv=780)" ~target
            ~countdowns:
              [ { label = "Encounter"; remaining_ms = 60_000; until_ms } ]
            ();
          on_phase ~phase:"Final 1PK re-anchor" ~target ();
          on_phase ~phase:"Triggering" ~target ();
          base.trigger_encounter ~on_phase cfg anchor);
    }
  in
  ignore (WF.run ~steps opts : WF.outcome);
  let updates = List.rev !history in
  let phase_of items =
    items
    |> List.find_opt (fun (c : Wire.Watch.counter) -> c.label = "Phase")
    |> Option.map (fun (c : Wire.Watch.counter) -> c.value)
  in
  let countdown_of items =
    items
    |> List.find_opt (fun (c : Wire.Watch.counter) -> c.label = "Encounter")
    |> Option.map (fun (c : Wire.Watch.counter) -> (c.value, c.until_ms))
  in
  check_eq "emitted phases in order"
    ~expected:
      [
        Some "0PK seed";
        Some "Enter chamber";
        Some "1PK anchor";
        Some "Waiting (adv=780)";
        Some "Final 1PK re-anchor";
        Some "Triggering";
        Some "Triggering";
        Some "Shiny found";
      ]
    ~actual:(List.map phase_of updates);
  check_eq "countdown set during Waiting and cleared on re-anchor/trigger"
    ~expected:
      [ None; None; None; Some ("1:00", Some until_ms); None; None; None; None ]
    ~actual:(List.map countdown_of updates)

(* No eye template, at the pedestal or in the chamber: the hunt stops at once,
   with no soft reset and no seed search or trigger after it. *)
let test_eye_cut_failure_stops place =
  let resets = ref 0 and searched = ref 0 and triggered = ref 0 in
  let delay = ref None in
  let opts = { (default_opts ()) with max_attempts = 5 } in
  let base =
    make_fake_steps ~readings:[ shiny_reading ] ~resets ~captured_delay_ms:delay
      ()
  in
  let steps =
    {
      base with
      ready_eye =
        (fun p -> if p = place then Error "saw 0 blink(s), need 2" else Ok ());
      reidentify_in_chamber =
        (fun ~base_state:_ ->
          incr searched;
          Ok dummy_anchor);
      trigger_encounter =
        (fun ~on_phase:_ _ _ ->
          incr triggered;
          Ok (dummy_trigger_outcome ~shiny:E.Star));
    }
  in
  (match WF.run ~steps opts with
  | WF.Exhausted { attempts = 1; last_reason } ->
      check_eq "stop names the cut" ~expected:true
        ~actual:(string_contains ~sub:"saw 0 blink" last_reason)
  | _ -> fail "expected a failed eye cut to stop on attempt 1");
  check_eq "no soft reset after a failed cut" ~expected:0 ~actual:!resets;
  check_eq "no re-identification after a failed cut" ~expected:0
    ~actual:!searched;
  check_eq "no trigger after a failed cut" ~expected:0 ~actual:!triggered

let () =
  test_eye_cut_failure_stops WF.Pedestal;
  test_eye_cut_failure_stops WF.Chamber;
  test_shiny_hit_attempt_one ();
  test_standing_at_encounter_routes ();
  test_retry_then_shiny_attempt_two ();
  test_non_shiny_parks_for_calibration ();
  test_exhausted_max_attempts ();
  test_precheck_skips_chamber_when_no_early_shiny ();
  test_precheck_rejects_past_max_advance ();
  test_invalid_options_rejected ();
  test_watch_counters_and_countdown ();
  test_confirm_models_line ();
  print_endline "OK"

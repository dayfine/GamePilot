(* A wild RNG miss on the Switch: which foes the calibration catch takes
   (Wild_calibration_catch: catch rate 50 and up), and an uncaught miss, or
   one whose foe fled, setting its target aside so the next attempt times
   another
   (Rng_calibrated_steps). *)

open OUnit2
open Matchers
open Frlg_actions

let caught species =
  Option.is_some
    (Wild_calibration_catch.policy ~log:ignore ~ball:"ultra-ball"
       ~species:(fun () -> Some species)
       ())

let bool = equal_to ~printer:string_of_bool

let catch_cases =
  [
    ( "fearow (90) is caught" >:: fun _ ->
      assert_that (caught "fearow") (bool true) );
    ( "persian (90) is caught" >:: fun _ ->
      assert_that (caught "persian") (bool true) );
    ( "marowak (75) is caught" >:: fun _ ->
      assert_that (caught "marowak") (bool true) );
    ( "onix (45) is left uncaught" >:: fun _ ->
      assert_that (caught "onix") (bool false) );
    ( "gyarados (45) is left uncaught" >:: fun _ ->
      assert_that (caught "gyarados") (bool false) );
  ]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let no_waits : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 0;
    csf_delay_ms = 0;
    recap_delay_ms = 0;
    teachy_delay_ms = 0;
    ingame_delay_ms = 0;
  }

let target seed advance : Rng_calibrated_steps.rng_target =
  {
    seed;
    table_delay_ms = 0;
    advance;
    timings = no_waits;
    description = Printf.sprintf "%04X / %d" seed advance;
    adapt_policy = Fun.id;
  }

let first_target = target 0x1E44 1705

(* A Switch spec whose misses are all left uncaught; [find_target] keeps the
   exclusions each later attempt is timed with. *)
let uncaught_spec ~seen_exclusions : Rng_calibrated_steps.spec =
  let capture =
    Result.get_ok
      (Capture_plan.read ~where:""
         (obj {|{"species": "onix", "ball": "ultra-ball", "balls": 10}|}))
  in
  {
    prefix = "Wild RNG";
    is_switch = true;
    total_attempts = 5;
    cal_ball_row = None;
    capture;
    catch_mode = Throw_only;
    visual_shiny_check = true;
    keeps_shiny = Fun.const true;
    keep_plain = false;
    initial_boot_offset_ms = 0;
    initial_ingame_offset = 0;
    calibration_catch = (fun ~species:_ -> None);
    initial_target = first_target;
    find_target =
      (fun ~boot_offset_ms:_ ~ingame_offset:_ ~csf_offset:_ ~exclude_targets ->
        seen_exclusions := exclude_targets;
        Ok (target 0x2A01 900));
    find_encounter = (fun _ () -> false);
    reset_mode = Mgba;
    calibrate_miss =
      (fun ~label:_
        ~slot:_
        ~target:_
        ~calibrator
        ~used_boot_offset_ms:_
        ~used_ingame_offset:_
        ~used_csf_offset:_
        _
      -> (calibrator, None));
  }

(* Attempt 1 at [first_target], its miss left uncaught, then attempt 2: the
   targets attempt 2 is timed without, and the targets [on_exclude] was told. *)
let miss_then_next ?run_catch ?calibration_catch () =
  let seen_exclusions = ref [] and told = ref [] in
  let spec = uncaught_spec ~seen_exclusions in
  let calibration_catch =
    Option.value calibration_catch ~default:spec.calibration_catch
  in
  let steps =
    Rng_calibrated_steps.make ~log:ignore
      ~on_exclude:(fun t -> told := t :: !told)
      ?run_catch
      { spec with calibration_catch }
  in
  let catch = Option.get steps.policy_catch in
  ignore (catch.find_encounter () : bool);
  ignore (catch.on_miss ~party:1 : Wild_rng.miss_catch option);
  ignore (catch.find_encounter () : bool);
  (!seen_exclusions, !told)

let uncaught_miss () = miss_then_next ()

(* The miss is caught for calibration, and its foe flees (console B's Safari
   Rhyhorn, 2026-12-21: one aim timed four times running). *)
let fled_miss () =
  miss_then_next
    ~run_catch:(fun ~log:_ _ _ ->
      Foe_ended { turns = 1; balls_thrown = 1; switches = 0; heals = 0 })
    ~calibration_catch:(fun ~species:_ ->
      Wild_calibration_catch.policy ~log:ignore ~ball:"safari-ball"
        ~species:(fun () -> Some "rhyhorn")
        ())
    ()

let pairs =
  equal_to ~printer:(fun l ->
      String.concat ";"
        (List.map (fun (s, a) -> Printf.sprintf "%04X/%d" s a) l))

let uncaught_cases =
  [
    ( "an uncaught miss's target is excluded from the next attempt" >:: fun _ ->
      assert_that (fst (uncaught_miss ())) (pairs [ (0x1E44, 1705) ]) );
    ( "an uncaught miss tells on_exclude its target" >:: fun _ ->
      assert_that (snd (uncaught_miss ())) (pairs [ (0x1E44, 1705) ]) );
    ( "a fled miss's target is excluded from the next attempt" >:: fun _ ->
      assert_that (fst (fled_miss ())) (pairs [ (0x1E44, 1705) ]) );
    ( "a fled miss tells on_exclude its target" >:: fun _ ->
      assert_that (snd (fled_miss ())) (pairs [ (0x1E44, 1705) ]) );
  ]

(* A shiny Nidorino met by a hunt that keeps only Exeggcute and Rhyhorn, or a
   foe read as [foe]: what [leave_shiny] answers, and attempt 2's exclusions. *)
let shiny_met ?(skip_other_shinies = false) foe =
  let seen_exclusions = ref [] in
  let spec = uncaught_spec ~seen_exclusions in
  let keeps_shiny s = List.mem s [ "exeggcute"; "rhyhorn" ] in
  let steps =
    Rng_calibrated_steps.make ~log:ignore
      ~read_foe:(fun () -> foe)
      {
        spec with
        keeps_shiny;
        capture = { spec.capture with skip_other_shinies };
      }
  in
  let catch = Option.get steps.policy_catch in
  ignore (catch.find_encounter () : bool);
  let left = catch.leave_shiny () in
  ignore (catch.find_encounter () : bool);
  (left, !seen_exclusions)

let left_as =
  equal_to ~printer:(function
    | None -> "caught"
    | Some (Wild_rng.Skip species) -> "reset: " ^ species
    | Some (Hand_over species) -> "handed over: " ^ species)

let not_kept_cases =
  [
    ( "a shiny the hunt does not list is handed over" >:: fun _ ->
      assert_that
        (fst (shiny_met (Some "nidorino")))
        (left_as (Some (Wild_rng.Hand_over "nidorino"))) );
    ( "a shiny the plan skips is reset" >:: fun _ ->
      assert_that
        (fst (shiny_met ~skip_other_shinies:true (Some "nidorino")))
        (left_as (Some (Wild_rng.Skip "nidorino"))) );
    ( "a left shiny's target is excluded from the next attempt" >:: fun _ ->
      assert_that (snd (shiny_met (Some "nidorino"))) (pairs [ (0x1E44, 1705) ])
    );
    ( "a shiny the hunt keeps is caught" >:: fun _ ->
      assert_that (fst (shiny_met (Some "rhyhorn"))) (left_as None) );
    ( "a kept shiny's target stays" >:: fun _ ->
      assert_that (snd (shiny_met (Some "rhyhorn"))) (pairs []) );
    ( "a shiny whose name does not read is caught" >:: fun _ ->
      assert_that (fst (shiny_met None)) (left_as None) );
  ]

type summary =
  [ `Shiny of string | `Not_shiny of Rng_miss_calibration.summary_miss option ]

let plain species : summary =
  let observation : Frlg_rng.Rng_miss_search.observation =
    { nature = None; gender = Unknown; level = 25; stats = None }
  in
  `Not_shiny (Some { species; observation })

type hunt = {
  end_ : string;
  resets : int;
  calibrated : int;
  party : string list;
  line : string;
}
[@@deriving test_matcher]

(* An Onix hunt of 2 attempts whose intros all read [intro]: every foe is
   caught, and attempt [n]'s summary is the [n]th of [summaries]. *)
let hunt ?(intro = Frlg_readers.Shiny_encounter_reader.Not_shiny) ~keep_plain
    summaries =
  let resets = ref 0 and calibrated = ref 0 in
  let caught : Pokemon_catch.Catch_runner.outcome =
    Caught { turns = 1; balls_thrown = 1; switches = 0; heals = 0 }
  in
  let spec = uncaught_spec ~seen_exclusions:(ref []) in
  let steps =
    Rng_calibrated_steps.make ~log:ignore ~show_counters:ignore
      ~run_catch:(fun ~log:_ _ _ -> caught)
      ~read_foe:(fun () -> None)
      ~finish_catch:(Fun.const true)
      ~read_summary:(fun ~log:_ ~target:_ ~species:_ ~slot:_ ~read_miss:_ ->
        List.nth summaries (!resets - 1))
      {
        spec with
        keep_plain;
        calibration_catch =
          (fun ~species:_ ->
            Some (Wild_rng_plan.throw_only_policy spec.capture));
        find_encounter =
          (fun _ () ->
            incr resets;
            true);
        calibrate_miss =
          (fun ~label:_
            ~slot:_
            ~target:_
            ~calibrator
            ~used_boot_offset_ms:_
            ~used_ingame_offset:_
            ~used_csf_offset:_
            _
          ->
            incr calibrated;
            (calibrator, None));
      }
  in
  let reading : Frlg_readers.Shiny_encounter_reader.reading =
    { verdict = intro; wild_intro_ms = None; phase = Intro_complete }
  in
  let live = Option.get steps.policy_catch in
  let policy_catch =
    Some
      {
        live with
        detect_shiny = Some (Fun.const reading);
        catch_battle = (fun ~shiny:_ -> caught);
        finish_catch = Fun.const true;
      }
  in
  let r =
    Wild_rng.run
      { steps with policy_catch }
      { spec.capture with max_encounters = 2 }
      ~party:0
  in
  let joined = Capture.party_after (Party_roster.of_list []) in
  {
    end_ = Option.value (Wild_rng.failure_code r.end_) ~default:"passes";
    resets = !resets;
    calibrated = !calibrated;
    party =
      Option.fold ~none:[]
        ~some:(fun c -> Party_roster.to_list (joined c))
        r.capture;
    line = Wild_rng.message r;
  }

let int = equal_to ~printer:string_of_int
let text = equal_to ~printer:Fun.id
let party = equal_to ~printer:(String.concat ",")
let onix = plain (Some "onix")
let geodude = plain (Some "geodude")

let ends ?(calibrated = __) ?(line = __) ~end_ ~resets members =
  match_hunt ~end_:(text end_) ~resets:(int resets) ~calibrated
    ~party:(party members) ~line

let missed = "wild_rng_not_shiny_intro"

let keep_plain_cases =
  [
    ( "a plain target is kept, calibrated on first, and called plain"
    >:: fun _ ->
      assert_that
        (hunt ~keep_plain:true [ onix; onix ])
        (ends ~end_:"passes" ~resets:1 ~calibrated:(int 1)
           ~line:(contains_substring "PLAIN, not shiny")
           [ "onix" ]) );
    ( "without keep_plain a plain target is reset" >:: fun _ ->
      assert_that
        (hunt ~keep_plain:false [ onix; onix ])
        (ends ~end_:missed ~resets:2 ~calibrated:(int 2) []) );
    ( "a plain catch of another species is reset" >:: fun _ ->
      assert_that
        (hunt ~keep_plain:true [ geodude; onix ])
        (ends ~end_:"passes" ~resets:2 [ "onix" ]) );
    ( "a plain catch whose name does not read is reset" >:: fun _ ->
      assert_that
        (hunt ~keep_plain:true [ plain None; `Not_shiny None ])
        (ends ~end_:missed ~resets:2 []) );
    ( "a plain target after an unread intro is kept" >:: fun _ ->
      assert_that
        (hunt ~intro:Unknown ~keep_plain:true [ onix; onix ])
        (ends ~end_:"passes" ~resets:1 [ "onix" ]) );
    ( "without keep_plain a plain target after an unread intro is reset"
    >:: fun _ ->
      assert_that
        (hunt ~intro:Unknown ~keep_plain:false [ onix; `Shiny "onix" ])
        (ends ~end_:"passes" ~resets:2
           ~line:(contains_substring "is shiny")
           [ "onix" ]) );
    ( "a shiny is still called shiny" >:: fun _ ->
      assert_that
        (hunt ~intro:Shiny ~keep_plain:true [ `Shiny "onix" ])
        (ends ~end_:"passes" ~resets:1 ~calibrated:(int 0)
           ~line:(contains_substring "is shiny")
           [ "onix" ]) );
    ( "a missed intro whose summary has the star is a shiny" >:: fun _ ->
      assert_that
        (hunt ~keep_plain:true [ `Shiny "onix" ])
        (ends ~end_:"passes" ~resets:1
           ~line:(contains_substring "is shiny")
           [ "onix" ]) );
    ( "a missed intro whose summary has the star on another species passes, \
       named as that species"
    >:: fun _ ->
      assert_that
        (hunt ~keep_plain:true [ `Shiny "geodude"; onix ])
        (ends ~end_:"passes" ~resets:1
           ~line:(contains_substring "is shiny")
           [ "geodude" ]) );
    ( "a plain target after a shiny intro is kept for a person to look at"
    >:: fun _ ->
      assert_that
        (hunt ~intro:Shiny ~keep_plain:true [ onix; onix ])
        (ends ~end_:"passes" ~resets:1
           ~line:(contains_substring "intro read as SHINY")
           [ "onix" ]) );
  ]

let show_miss_gender : Frlg_rng.Rng_miss_search.gender -> string = function
  | Male -> "Male"
  | Female -> "Female"
  | Genderless -> "Genderless"
  | Unknown -> "Unknown"

let miss_gender = equal_to ~printer:show_miss_gender

let gender_cases =
  let of_summary ~species g =
    Rng_miss_calibration.gender_of_summary ~species g
  in
  [
    ( "nidoran-m without gender icon resolves to Male" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "nidoran-m") (Some Genderless))
        (miss_gender Male) );
    ( "nidoran-f without gender icon resolves to Female" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "nidoran-f") (Some Genderless))
        (miss_gender Female) );
    ( "nidoran-m with explicit Male icon stays Male" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "nidoran-m") (Some Male))
        (miss_gender Male) );
    ( "nidoran-f with explicit Female icon stays Female" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "nidoran-f") (Some Female))
        (miss_gender Female) );
    ( "genderless species without icon stays Genderless" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "zapdos") (Some Genderless))
        (miss_gender Genderless) );
    ( "unread species without icon stays Genderless" >:: fun _ ->
      assert_that
        (of_summary ~species:None (Some Genderless))
        (miss_gender Genderless) );
    ( "pidgey keeps Male and Female icons" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "pidgey") (Some Male))
        (miss_gender Male);
      assert_that
        (of_summary ~species:(Some "pidgey") (Some Female))
        (miss_gender Female) );
    ( "timed-out gender read becomes Unknown even for nidoran-m" >:: fun _ ->
      assert_that
        (of_summary ~species:(Some "nidoran-m") None)
        (miss_gender Unknown) );
  ]

(* The foe a miss's catch is told of is [read_foe]'s. *)
let miss_told foe =
  let spec = uncaught_spec ~seen_exclusions:(ref []) in
  let told = ref None in
  let calibration_catch ~species =
    told := species ();
    None
  in
  let steps =
    Rng_calibrated_steps.make ~log:ignore
      ~read_foe:(fun () -> foe)
      { spec with calibration_catch }
  in
  let catch = Option.get steps.policy_catch in
  ignore (catch.find_encounter () : bool);
  ignore (catch.on_miss ~party:1 : Wild_rng.miss_catch option);
  !told

let met_at ~species location =
  Wild_rng_plan.decode
    ~fallback:{ tid = Some 12345; sid = Some 54321 }
    (obj
       (Printf.sprintf
          {|{"species": "%s", "location": "%s", "frame_model": "switch", "ball": "ultra-ball", "balls": 10}|}
          species location))
  |> Result.get_ok |> Wild_foe.species

let foe = equal_to ~printer:[%show: string option]
let foes = equal_to ~printer:[%show: string list option]

let foe_read_cases =
  [
    ( "a miss's catch is told the foe read_foe reads" >:: fun _ ->
      assert_that (miss_told (Some "gyarados")) (foe (Some "gyarados")) );
    ( "Route 24's grass: its species and the roamers" >:: fun _ ->
      assert_that
        (met_at ~species:"abra" "route_24")
        (foes
           (Some
              [
                "abra";
                "caterpie";
                "entei";
                "kakuna";
                "metapod";
                "oddish";
                "pidgey";
                "raikou";
                "suicune";
                "weedle";
              ])) );
    ( "an Unown chamber: the battle names no letter" >:: fun _ ->
      assert_that
        (met_at ~species:"unown-h" "tanoby_ruins_liptoo_chamber")
        (foes (Some [ "entei"; "raikou"; "suicune"; "unown" ])) );
  ]

let route3_nidoran_search_cases =
  let route3_slots () =
    let plan =
      Result.get_ok
        (Wild_rng_plan.decode
           ~fallback:{ tid = Some 12345; sid = Some 54321 }
           (obj
              {|{"species": "nidoran-m", "location": "route_3", "frame_model": "switch", "ball": "ultra-ball", "balls": 10}|}))
    in
    (plan, Result.get_ok (Wild_rng_plan.slots plan))
  in
  [
    ( "search_miss matches iconless nidoran-m on Route 3 near seed 7E92"
    >:: fun _ ->
      let plan, slots = route3_slots () in
      let target : Rng_miss_calibration.target =
        {
          seeds = plan.seeds;
          seed_shift = plan.seed_shift;
          seed = 0x7E92;
          delay_ms = 31470;
          advance = 1607;
        }
      in
      let obs : Frlg_rng.Rng_miss_search.observation =
        {
          nature = Frlg_rng.Base_stats.nature_of_name "Serious";
          gender = Genderless;
          level = 6;
          stats =
            Some { hp = 22; atk = 12; def = 11; spa = 9; spd = 11; spe = 11 };
        }
      in
      let _, _, hits =
        Option.get
          (Rng_miss_calibration.search_miss ~log:ignore ~label:"Wild RNG"
             ~species:"nidoran-m"
             ~encounter:(Wild { slots; super_rod = false })
             ~target
             ~advances_radius:Frlg_rng.Rolling_calibrator.advances_radius obs)
      in
      assert_that (hits <> []) (bool true);
      let nearest = List.hd hits in
      assert_that
        (nearest.seed, nearest.advance)
        (equal_to
           ~printer:(fun (s, a) -> Printf.sprintf "%04X/%d" s a)
           (0x7E92, 1608)) );
  ]

let parity_locked_calibrator () =
  let module RC = Frlg_rng.Rolling_calibrator in
  let step cal delta =
    match
      RC.record cal ~used_boot_offset_ms:0 ~used_ingame_offset:0
        ~used_csf_offset:0.0
        ~hits:[ (0, delta) ]
    with
    | Updated { state; _ } -> state
    | Nothing_matched | Tied _ -> failwith "expected updated calibrator"
  in
  List.fold_left step RC.empty [ -1; 1; -1 ]

let parity_exclusion_cases =
  [
    ( "a parity-locked unchanged aim excludes its target once" >:: fun _ ->
      let seen_exclusions = ref [] and told = ref [] in
      let locked = parity_locked_calibrator () in
      assert_that (Frlg_rng.Rolling_calibrator.parity_locked locked) (bool true);
      let est : Frlg_rng.Rolling_calibrator.estimate =
        {
          boot_offset_ms = 0;
          ingame_offset = 0;
          csf_offset = 0.5;
          sample_count = 3;
        }
      in
      let spec = uncaught_spec ~seen_exclusions in
      let steps =
        Rng_calibrated_steps.make ~log:ignore ~show_counters:ignore
          ~on_exclude:(fun pair -> told := pair :: !told)
          ~read_summary:(fun ~log:_ ~target:_ ~species:_ ~slot:_ ~read_miss:_ ->
            plain (Some "onix"))
          {
            spec with
            calibrate_miss =
              (fun ~label:_
                ~slot:_
                ~target:_
                ~calibrator:_
                ~used_boot_offset_ms:_
                ~used_ingame_offset:_
                ~used_csf_offset:_
                _
              -> (locked, Some est));
          }
      in
      let catch = Option.get steps.policy_catch in
      ignore (catch.find_encounter () : bool);
      ignore (steps.summary_at 1 : Wild_rng.summary_reading);
      ignore (catch.find_encounter () : bool);
      assert_that !told (pairs [ (0x1E44, 1705) ]);
      assert_that !seen_exclusions (pairs [ (0x1E44, 1705) ]) );
  ]

(* Fake Effects handler for Summary Page 1 + Page 2: level reads Lv 5, species
   reads PICHU, gender is genderless, Page 2 appears after RIGHT with fixed
   stats, and each nature read pops the next candidate from [natures] (repeating
   the last once exhausted). *)
let read_miss_with_natures natures =
  let remaining = ref natures in
  let current_nature = ref "" in
  let nature_reads = ref 0 in
  let subscribed = ref ([] : string list) in
  let on_page2 = ref false in
  let next_nature () =
    incr nature_reads;
    match !remaining with
    | [ last ] -> current_nature := last
    | x :: rest ->
        current_nature := x;
        remaining := rest
    | [] -> current_nature := ""
  in
  let solid r g b : Wire.probe_result =
    Color_stats { mean = { r; g; b }; stddev = { r = 0.; g = 0.; b = 0. } }
  in
  let page_probes () =
    if !on_page2 then
      [
        ("summary.page1", solid 130. 96. 58.);
        ("summary.page2", solid 250. 250. 250.);
        ("summary.page3", solid 0. 85. 170.);
      ]
    else
      [
        ("summary.page1", solid 250. 250. 250.);
        ("summary.page2", solid 0. 85. 170.);
        ("summary.page3", solid 0. 85. 170.);
      ]
  in
  let probe_value id : Wire.probe_result =
    if id = "summary.gender.female" || id = "summary.gender.male" then
      Color_count { fraction = 0.; mean = None }
    else
      let matched =
        id = "summary_level.0/5"
        || id = "summary_species/PICHU"
        || id = "summary_nature/" ^ !current_nature
        || id = "summary_hp.0/5" || id = "summary_stat.0.0/9"
        || id = "summary_stat.1.0/9" || id = "summary_stat.2.0/9"
        || id = "summary_stat.3.0/9" || id = "summary_stat.4.0/9"
      in
      Template_match { score = (if matched then 0. else 1.); x = 0.; y = 0. }
  in
  let frame () : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        page_probes () @ List.map (fun id -> (id, probe_value id)) !subscribed;
    }
  in
  let pressed_right = function
    | Wire.Press { buttons; _ } -> List.mem Wire.Right buttons
    | _ -> false
  in
  let miss = ref None in
  let run () =
    Menu_input.run (fun () -> miss := Rng_miss_calibration.read_summary_miss ())
  in
  let result =
    Effect.Deep.match_with run ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            match eff with
            | Effects.Upload_template _ ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k "fake_hash")
            | Effects.Subscribe ps ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let ids = List.map (fun (p : Wire.probe_spec) -> p.id) ps in
                    if
                      List.exists
                        (String.starts_with ~prefix:"summary_nature/")
                        ids
                    then next_nature ();
                    subscribed := ids @ !subscribed;
                    Effect.Deep.continue k ids)
            | Effects.Unsubscribe ids ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    subscribed :=
                      List.filter (fun id -> not (List.mem id ids)) !subscribed;
                    Effect.Deep.continue k ids)
            | Effects.Submit cmds ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    if List.exists pressed_right cmds then on_page2 := true;
                    Effect.Deep.continue k
                      { Wire.batch_id = ""; seq = 1; t_ms = 0. })
            | Effects.Race (cmds, condition) ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    if List.exists pressed_right cmds then on_page2 := true;
                    let m = frame () in
                    let res =
                      if condition m then Effects.Stopped m
                      else
                        Effects.Finished
                          { Wire.batch_id = ""; seq = 1; t_ms = 0. }
                    in
                    Effect.Deep.continue k res)
            | Effects.Read ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k (Some (frame ())))
            | Effects.Await (condition, _) ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let m = frame () in
                    let res =
                      if condition m then Effects.Holds m else Effects.Timeout
                    in
                    Effect.Deep.continue k res)
            | _ -> None);
      }
  in
  (result, !miss, !nature_reads)

let nature_opt = equal_to ~printer:[%show: int option]

let settled_nature_cases =
  let bold = Frlg_rng.Base_stats.nature_of_name "Bold" in
  [
    ( "settled nature rejects a transient 1-frame misread" >:: fun _ ->
      let res, miss, reads =
        read_miss_with_natures
          [ "SERIOUS nature."; "BOLD nature."; "BOLD nature." ]
      in
      assert_that (Result.is_ok res) (bool true);
      let m = Option.get miss in
      assert_that m.observation.nature (nature_opt bold);
      assert_that reads (int 3) );
    ( "settled nature accepts two agreeing frames immediately" >:: fun _ ->
      let res, miss, reads =
        read_miss_with_natures [ "BOLD nature."; "BOLD nature." ]
      in
      assert_that (Result.is_ok res) (bool true);
      let m = Option.get miss in
      assert_that m.observation.nature (nature_opt bold);
      assert_that reads (int 2) );
    ( "unsettled alternating nature reads return None" >:: fun _ ->
      let alternating =
        List.init 14 (fun i ->
            if i mod 2 = 0 then "SERIOUS nature." else "BOLD nature.")
      in
      let res, miss, _ = read_miss_with_natures alternating in
      assert_that (Result.is_ok res) (bool true);
      let m = Option.get miss in
      assert_that m.observation.nature (nature_opt None) );
  ]

let () =
  run_test_tt_main
    ("wild miss calibration"
    >::: catch_cases @ uncaught_cases @ not_kept_cases @ keep_plain_cases
         @ gender_cases @ foe_read_cases @ route3_nidoran_search_cases
         @ parity_exclusion_cases @ settled_nature_cases)

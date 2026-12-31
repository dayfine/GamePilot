module T = Frlg_rng.Rng_timings
module P = Wild_rng_plan
module RC = Frlg_rng.Rolling_calibrator

let capture_steps ~log ?(show_counters = ignore) ~find_encounter
    (plan : Capture_plan.t) =
  let spot = ref (Pacing.on_patch None) in
  let base = Capture_steps.make ~log ~spot plan in
  let total = plan.max_encounters and attempt = ref 0 in
  let report phase =
    show_counters
      (Wild_rng.watch_counters ~attempt:(max 1 !attempt) ~total ~phase)
  in
  let reporting phase f () =
    report phase;
    f ()
  in
  {
    base with
    find_encounter =
      (fun () ->
        incr attempt;
        report "reset";
        find_encounter ());
    read_encounter = reporting "encounter" base.read_encounter;
    throw_ball = reporting "catch" base.throw_ball;
    flee = (fun () -> true);
  }

let legacy_catch ~log ?show_counters ~find_encounter capture ~party =
  Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
      Capture.run
        (capture_steps ~log ?show_counters ~find_encounter capture)
        capture ~party)

let keep_shiny_frame = Summary_shiny_check.keep_shiny_frame

let keep_if_shiny ~log ~species
    (reading : Frlg_readers.Shiny_encounter_reader.reading) =
  if reading.verdict = Shiny then keep_shiny_frame ~log ~species "encounter";
  reading

type policy = Pokemon_catch.Catch_state.policy

type run_catch =
  log:(string -> unit) ->
  Battle_catch_steps.config ->
  policy ->
  Pokemon_catch.Catch_runner.outcome

let catch_in_battle ~log config policy =
  Battle_catch_steps.with_probes (fun () ->
      Pokemon_catch.Catch_runner.run ~log
        (Battle_catch_steps.make ~log config)
        policy)

(* A possible shiny's limits: the bag's balls, not the plan's count. *)
let whole_bag (policy : policy) =
  let max_balls = Capture_plan.max_ball_bound in
  let max_turns = Catch_policies.turns_per_ball * max_balls in
  { policy with max_balls; max_turns }

let make_policy_catch ~log ~reset_mode ~species ~find_encounter
    ~visual_shiny_check ~on_miss ?(leave_shiny = fun () -> None)
    ?(run_catch : run_catch = catch_in_battle) ~config ~adapt ~policy () :
    Wild_rng.policy_catch_steps =
  let detect () =
    keep_if_shiny ~log ~species
      (Frlg_readers.Shiny_encounter_detector.detect ())
  in
  let detect_shiny = if visual_shiny_check then Some detect else None in
  {
    find_encounter;
    detect_shiny;
    on_miss;
    leave_shiny;
    catch_battle =
      (fun ~shiny ->
        let policy = adapt () policy in
        run_catch ~log config (if shiny then whole_bag policy else policy));
    finish_catch = Capture_steps.finish_catch ~log;
    hand_over = Rng_reset.hand_over ~log reset_mode;
  }

let ball_row_catch ?(master_ok = false) ~ball_row
    ( (config : Battle_catch_steps.config),
      (policy : Pokemon_catch.Catch_state.policy) ) =
  let master_ok = master_ok || Battle_ball.named_master policy.ball_name in
  ( { config with ball = On_row { row = ball_row; master_ok } },
    { policy with ball_name = Printf.sprintf "row %d's ball" ball_row } )

(* What may be a shiny is thrown the plan's ball, else the next best one: it is
   not lost for want of a ball. *)
let shiny_ball_catch ?shiny_ball_row
    ((config : Battle_catch_steps.config), policy) =
  match shiny_ball_row with
  | Some ball_row -> ball_row_catch ~ball_row (config, policy)
  | None -> ({ config with ball = Battle_ball.named_or_next_best }, policy)

let policy_catch_for ~log ?(reset_mode = Rng_reset.Mgba) ~find_encounter
    ?(on_miss = fun ~party:_ -> None) ?leave_shiny ?run_catch
    ?(adapt = fun () -> Fun.id) ?shiny_ball_row ~catch_mode ~visual_shiny_check
    capture =
  let species = Capture_plan.target_name capture.Capture_plan.target in
  let mk ~visual_shiny_check (config, policy) =
    let config, policy = shiny_ball_catch ?shiny_ball_row (config, policy) in
    make_policy_catch ~log ~reset_mode ~species ~find_encounter ~on_miss
      ?leave_shiny ?run_catch ~adapt ~visual_shiny_check ~config ~policy ()
  in
  match (catch_mode, visual_shiny_check) with
  | P.Throw_only, false -> None
  | P.Throw_only, true ->
      Some
        (mk ~visual_shiny_check:true
           (P.default_catch_config, P.throw_only_policy capture))
  | P.Catch_policy { policy; config }, visual_shiny_check ->
      Some (mk ~visual_shiny_check (config, policy))

let check_summary = Summary_shiny_check.check_summary

type rng_target = {
  seed : int;
  table_delay_ms : int;
  advance : int;
  timings : T.t;
  description : string;
  adapt_policy : policy -> policy;
}

let miss_target ~seeds ~seed_shift (target : rng_target) :
    Rng_miss_calibration.target =
  {
    seeds;
    seed_shift;
    seed = target.seed;
    delay_ms = target.table_delay_ms;
    advance = target.advance;
  }

type spec = {
  prefix : string;
  is_switch : bool;
  total_attempts : int;
  cal_ball_row : int option;
  capture : Capture_plan.t;
  catch_mode : P.catch_mode;
  visual_shiny_check : bool;
  keeps_shiny : string -> bool;
  keep_plain : bool;
  initial_boot_offset_ms : int;
  initial_ingame_offset : int;
  calibration_catch :
    species:(unit -> string option) -> Pokemon_catch.Catch_state.policy option;
  initial_target : rng_target;
  find_target :
    boot_offset_ms:int ->
    ingame_offset:int ->
    csf_offset:float ->
    exclude_targets:(int * int) list ->
    (rng_target, string) result;
  find_encounter : T.t -> unit -> bool;
  reset_mode : Rng_reset.mode;
  calibrate_miss :
    label:string ->
    slot:int ->
    target:rng_target ->
    calibrator:RC.t ->
    used_boot_offset_ms:int ->
    used_ingame_offset:int ->
    used_csf_offset:float ->
    Rng_miss_calibration.summary_miss ->
    RC.t * RC.estimate option;
}

type live_state = {
  spec : spec;
  boot_offset_ms : int ref;
  ingame_offset : int ref;
  csf_offset : float ref;
  target : rng_target ref;
  calibrator : RC.t ref;
  excluded : (int * int) list ref;
  on_exclude : int * int -> unit;
  attempt : int ref;
  label : unit -> string;
}

let next_target st =
  incr st.attempt;
  if !(st.attempt) = 1 then Ok !(st.target)
  else
    st.spec.find_target ~boot_offset_ms:!(st.boot_offset_ms)
      ~ingame_offset:!(st.ingame_offset) ~csf_offset:!(st.csf_offset)
      ~exclude_targets:!(st.excluded)

let prepare_target ~log st () =
  match next_target st with
  | Error e ->
      log (st.label () ^ ": failed to recompute target: " ^ e);
      Error e
  | Ok tgt ->
      st.target := tgt;
      log (st.label () ^ ": " ^ tgt.description ^ ".");
      Ok tgt

let exclude_target st pair =
  if not (List.mem pair !(st.excluded)) then (
    st.excluded := pair :: !(st.excluded);
    st.on_exclude pair;
    true)
  else false

let skip_parity_locked ~log st (tgt : rng_target) next_cal =
  log
    (Printf.sprintf
       "%s: parity lock detected on seed %04X advance %d — skipping target and \
        resetting advance history."
       (st.label ()) tgt.seed tgt.advance);
  ignore (exclude_target st (tgt.seed, tgt.advance) : bool);
  st.calibrator := RC.reset next_cal

let apply_rolling_update ~log st tgt (next_cal, (est : RC.estimate)) =
  st.boot_offset_ms := est.boot_offset_ms;
  st.ingame_offset := est.ingame_offset;
  st.csf_offset := est.csf_offset;
  if st.spec.is_switch && RC.parity_locked next_cal then
    skip_parity_locked ~log st tgt next_cal
  else st.calibrator := next_cal

(* An aim a miss left unchanged tends to land on the same state again: time
   another target ({!RC.exclusions_after_miss}). *)
let keep_aim_moving ~log st (tgt : rng_target) est =
  let pair = (tgt.seed, tgt.advance) in
  let before = !(st.excluded) in
  let after =
    RC.exclusions_after_miss ~excluded:before ~target:pair
      ~used_boot_offset_ms:!(st.boot_offset_ms)
      ~used_ingame_offset:!(st.ingame_offset) est
  in
  if List.length after > List.length before && exclude_target st pair then
    log
      (Printf.sprintf "%s: aim unchanged; next, a target other than %04X / %d."
         (st.label ()) tgt.seed tgt.advance)

type read_summary =
  log:(string -> unit) ->
  target:rng_target ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny of string | `Not_shiny of Rng_miss_calibration.summary_miss option ]

(* A plain catch is kept by its species, so its summary is read on mGBA too. *)
let reads_misses spec = spec.is_switch || spec.keep_plain

let calibrated_summary_at ~log st ~(read_summary : read_summary) slot :
    Wild_rng.summary_reading =
  let species = Capture_plan.target_name st.spec.capture.target in
  let read_miss = reads_misses st.spec in
  match read_summary ~log ~target:!(st.target) ~species ~slot ~read_miss with
  | `Shiny caught -> Star caught
  | `Not_shiny None -> No_star None
  | `Not_shiny (Some miss) ->
      let tgt = !(st.target) in
      ( st.spec.calibrate_miss ~label:(st.label ()) ~slot ~target:tgt
          ~calibrator:!(st.calibrator) ~used_boot_offset_ms:!(st.boot_offset_ms)
          ~used_ingame_offset:!(st.ingame_offset)
          ~used_csf_offset:!(st.csf_offset) miss
      |> fun (next_cal, est) ->
        keep_aim_moving ~log st tgt est;
        match est with
        | Some est -> apply_rolling_update ~log st tgt (next_cal, est)
        | None -> st.calibrator := next_cal );
      No_star miss.species

(* The Safari Zone's misses are caught with its turns too (the fork's
   auto_catch_safari for every encounter), by the table of the species on the
   battle's opening (the fork's read_encounter): a miss is often another slot
   (testing-3: Exeggcute thrown at by Chansey's table). Unread: the plan's. *)
let miss_config ~foe_species = function
  | P.Catch_policy { config; _ } ->
      let read plan_species =
        Option.value (foe_species ()) ~default:plan_species
      in
      {
        P.default_catch_config with
        safari_species = Option.map read config.safari_species;
      }
  | P.Throw_only -> P.default_catch_config

(* The plan's ball by name, or the row cal_ball_row picks. That row's Master
   Ball is thrown only when the reset gives it back: not with [keep_plain]. *)
let calibration_ball (spec : spec) catch =
  match spec.cal_ball_row with
  | None -> catch
  | Some ball_row ->
      ball_row_catch ~master_ok:(not spec.keep_plain) ~ball_row catch

(* A visual miss caught for its Summary ({!calibration_ball}). A foe that got
   away (a Safari foe fled) leaves no sample, as an uncaught miss. *)
let calibration_catch ~log st ~(run_catch : run_catch) ~finish_catch
    ~foe_species ~summary_at ~party policy : Wild_rng.miss_catch option =
  log (st.label () ^ ": visual miss — catching it for calibration.");
  let config, policy =
    calibration_ball st.spec
      (miss_config ~foe_species st.spec.catch_mode, policy)
  in
  match run_catch ~log config policy with
  | Pokemon_catch.Catch_runner.Caught battle ->
      if finish_catch Capture.Party then
        Some { reading = summary_at (party + 1); battle }
      else (
        log (st.label () ^ ": calibration catch did not return to overworld.");
        None)
  | _ ->
      log (st.label () ^ ": calibration catch ended without catching.");
      keep_aim_moving ~log st !(st.target) None;
      None

(* Uncaught: no sample, so time another target (the fork keeps its own). *)
let calibration_on_miss ~log st ~read_foe ~run_catch ~finish_catch ~summary_at
    ~party =
  let read = lazy (read_foe ()) in
  let foe_species () = Lazy.force read in
  match st.spec.calibration_catch ~species:foe_species with
  | None ->
      log (st.label () ^ ": visual miss left uncaught: no sample.");
      keep_aim_moving ~log st !(st.target) None;
      None
  | Some policy ->
      calibration_catch ~log st ~run_catch ~finish_catch ~foe_species
        ~summary_at ~party policy

(* A shiny of a species the hunt does not list is not caught, and its target
   set aside: the same aim would meet the same shiny again. *)
let leave_shiny ~log st ~read_foe () =
  match read_foe () with
  | Some species when not (st.spec.keeps_shiny species) ->
      keep_aim_moving ~log st !(st.target) None;
      Some
        (if st.spec.capture.skip_other_shinies then Wild_rng.Skip species
         else Hand_over species)
  | Some _ | None -> None

let calibrated_catch ~log ~show_counters ~find_encounter ~prepare capture ~party
    =
  match prepare () with
  | Error e ->
      { Capture.end_ = Failed e; encounters = 0; balls_thrown = 0; caught = [] }
  | Ok (tgt : rng_target) ->
      legacy_catch ~log ~show_counters
        ~find_encounter:(find_encounter tgt.timings)
        capture ~party

(* The CSF a run starts from: the saved one, else the in-game offset's odd
   parity as one frame on the Switch (2 advances a frame). *)
let initial_csf_offset ?saved spec =
  match saved with
  | Some csf -> csf
  | None when spec.is_switch -> float_of_int (spec.initial_ingame_offset land 1)
  | None -> 0.0

let read_star : read_summary =
 fun ~log ~target:_ -> Summary_shiny_check.check_caught ~named:Fun.id ~log

let make ~log ?(show_counters = Watch_report.counters) ?initial_csf_offset:saved
    ?(calibrator = RC.empty) ?shiny_ball_row ?(excluded = [])
    ?(on_exclude = ignore) ?(run_catch = catch_in_battle)
    ?(read_foe = fun () -> Capture_steps.read_foe_species ())
    ?(finish_catch = Capture_steps.finish_catch ~log)
    ?(read_summary = read_star) (spec : spec) : Wild_rng.game_steps =
  let attempt = ref 0 and total = max 1 spec.total_attempts in
  let st =
    {
      spec;
      boot_offset_ms = ref spec.initial_boot_offset_ms;
      ingame_offset = ref spec.initial_ingame_offset;
      csf_offset = ref (initial_csf_offset ?saved spec);
      target = ref spec.initial_target;
      calibrator = ref calibrator;
      excluded = ref excluded;
      on_exclude;
      attempt;
      label =
        (fun () ->
          Printf.sprintf "%s (attempt %d/%d)" spec.prefix !attempt total);
    }
  in
  let prepare = prepare_target ~log st in
  let summary_at = calibrated_summary_at ~log st ~read_summary in
  let on_miss =
    if reads_misses spec then
      calibration_on_miss ~log st ~read_foe ~run_catch ~finish_catch ~summary_at
    else fun ~party:_ -> None
  in
  let find_encounter () =
    Result.fold (prepare ()) ~error:(Fun.const false)
      ~ok:(fun (t : rng_target) -> spec.find_encounter t.timings ())
  in
  {
    catch =
      calibrated_catch ~log ~show_counters ~find_encounter:spec.find_encounter
        ~prepare;
    policy_catch =
      policy_catch_for ~log ~reset_mode:spec.reset_mode ~find_encounter ~on_miss
        ~leave_shiny:(leave_shiny ~log st ~read_foe)
        ~run_catch
        ~adapt:(fun () -> !(st.target).adapt_policy)
        ?shiny_ball_row ~catch_mode:spec.catch_mode
        ~visual_shiny_check:spec.visual_shiny_check spec.capture;
    summary_at;
    keep_plain = spec.keep_plain;
    log;
    show_counters;
  }

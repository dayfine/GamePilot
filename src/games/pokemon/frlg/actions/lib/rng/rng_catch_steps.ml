module P = Wild_rng_plan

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

(* Safari Zone misses use the turn table of the species read on the battle's
   opening, since a miss is often another encounter slot; unread falls back to
   the plan's species. *)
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

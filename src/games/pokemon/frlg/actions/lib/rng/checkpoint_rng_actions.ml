open Checkpoint_state
module Failure = Pokemon_engine.Failure

(* A shiny of another species than the target's stands in for it, and for
   the stage [--options evolve] would have deposited it as: the plan's deposit
   of the target stores the catch ({!Party_roster.stand_in}). *)
let record_stand_in t (plan : Wild_rng_plan.t) r =
  let stand_in caught party for_ = Party_roster.stand_in party ~for_ caught in
  match (plan.capture.target, Wild_rng.caught_instead plan.capture r) with
  | Species target, Some caught ->
      let stored = Evolve_catch.stored_as t.config.program_options target in
      let named = List.sort_uniq compare [ target; stored ] in
      t.party := List.fold_left (stand_in caught) !(t.party) named
  | _ -> ()

(* The wild RNG catch ({!Wild_rng}): the target searched for, then either the
   legacy throw-only capture or optional visual shiny detection + policy catch
   ({!Battle_catch_steps}), and finally the summary's star. *)
let run_wild_rng t ?persistence ~max_rare_candies (plan : Wild_rng_plan.t) () =
  let log = t.config.log in
  let target =
    let csf_offset = Rng_miss_calibration.saved_csf persistence in
    let advance_parity = Rng_miss_calibration.locked_parity persistence in
    let exclude_targets = Rng_miss_calibration.saved_exclusions persistence in
    match
      Wild_rng_plan.target ~exclude_targets ?advance_parity ?csf_offset plan
    with
    | Ok target -> target
    | Error e -> Menu_input.fail "wild_rng_no_target" e
  in
  let game_steps =
    Wild_rng_steps.live_calibrated_game_steps ~log
      ~reset_mode:t.config.rng_reset_mode ?persistence ~max_rare_candies
      ~open_stage:t.config.open_stage plan target
  in
  let r =
    Wild_rng.run game_steps plan.capture ~party:(Party_roster.size !(t.party))
  in
  Option.iter (fun c -> t.party := Capture.party_after !(t.party) c) r.capture;
  record_stand_in t plan r;
  log (Wild_rng.message r);
  (* A shiny handed over repeats: nothing reloads to retry it. *)
  let repeats = Wild_rng.needs_takeover r.end_ in
  Option.iter
    (fun code -> Menu_input.fail ~repeats code (Wild_rng.message r))
    (Wild_rng.failure_code r.end_)

let actions = [ "wild_rng"; "gift_rng"; "static_rng"; "egg_rng" ]

let runs_rng (plan : Pokemon_engine.Plan.t) =
  List.exists
    (fun (e : Pokemon_engine.Plan.event) ->
      match (e.kind, e.way) with
      | Named_action _, Some action -> List.mem action actions
      | _ -> false)
    plan.checkpoint.events

let no_console =
  "Switch RNG calibration is kept per console and this run's console is not \
   known: pass --console ID (a console of consoles.json: gamepilot setup)"

(* The plan with the console's calibration applied, and where a miss's
   correction is saved: the console's entry, under the plan's press sequence. *)
let console_calibration ~apply ~press_sequence ?location plan console_id =
  let now_s = Frlg_rng.Switch_rng_calibration.wall_clock_s () in
  let persistence saved_entry =
    Rng_miss_calibration.persistence ?location ?saved_entry ~console_id
      ~press_sequence ~now_s ()
  in
  let calibrated entry =
    ( Option.fold ~none:plan ~some:(fun e -> apply e plan) entry,
      Some (persistence entry) )
  in
  Frlg_rng.Switch_rng_calibration.load_console ~console_id ()
  |> Result.map_error (Failure.cause ~repeats:true "bad_args")
  |> Result.map calibrated

(* On the "switch" frame model, the run's console's calibration; the run must
   know its console. *)
let apply_switch_calibration t ~frame_model ~apply ~press_sequence ?location
    plan =
  match (frame_model, t.config.console_id) with
  | "switch", None ->
      Error (Failure.cause ~repeats:true "no_console" no_console)
  | "switch", Some console_id ->
      console_calibration ~apply ~press_sequence ?location plan console_id
  | _ -> Ok (plan, None)

let load_wild_rng_fallback ?console_id options =
  match (Run_options.int options "tid", Run_options.int options "sid") with
  | Some _, Some _ -> Ok Wild_rng_plan.no_trainer_ids
  | _ ->
      Wild_rng_plan.load_trainer_ids ?console_id
        ~game:(Wild_rng_plan.version_of_options options)
        ()
      |> Result.map_error (Failure.cause ~repeats:true "bad_args")

let ( let* ) = Result.bind

(* The hunt's ball is looked for before its first reset: hours of resets for a
   shiny it could not catch as the plan says are not worth starting. *)
let check_ball ?ball_held t = function
  | None -> Ok ()
  | Some ball ->
      let live = Ball_in_bag.held ~log:t.config.log in
      Ball_in_bag.require ~held:(Option.value ball_held ~default:live) ball

let shiny_wild_rng ?ball_held t options args =
  let default_frame_model = t.config.default_frame_model in
  let* fallback =
    load_wild_rng_fallback ?console_id:t.config.console_id options
  in
  let* plan =
    Wild_rng_plan.decode ~options ~fallback ~default_frame_model args
  in
  let* plan =
    Unown_hunt.aimed ~options plan
    |> Result.map_error (Failure.cause ~repeats:true "bad_args")
  in
  let* max_rare_candies =
    Calibration_candies.read ~where:"wild_rng: " ~options args
    |> Result.map_error (Failure.cause ~repeats:true "bad_args")
  in
  let* plan, persistence =
    apply_switch_calibration t ~frame_model:plan.frame_model
      ~apply:Wild_rng_plan.apply_calibration
      ~press_sequence:
        (Frlg_rng.Press_sequence.wild
           ~fishing:(Wild_rng_plan.is_fishing plan.encounter_method))
      ~location:plan.location plan
  in
  let* () = check_ball ?ball_held t (Wild_rng_plan.named_ball plan) in
  Menu_input.run (run_wild_rng t ?persistence ~max_rare_candies plan)

let wild_rng ?ball_held t (_ : Pokemon_engine.Plan.event) args =
  let options = t.config.program_options in
  if Non_shiny_rng.is_shiny options then
    shiny_wild_rng ?ball_held t options args
  else
    let* encounter_method, plan = Non_shiny_rng.decode_wild ~options args in
    Menu_input.run (Non_shiny_rng.run_wild t ~encounter_method plan)

let run_gift_rng t ?persistence (plan : Gift_rng.plan) () =
  let log = t.config.log in
  if plan.dialog = Gift_dialog.Prize_counter then
    Game_corner.check_prize_coins ~options:t.config.program_options ~log
      plan.prize_row;
  let target =
    match Gift_rng.target plan with
    | Ok target -> target
    | Error e -> Menu_input.fail "gift_rng_no_target" e
  in
  let steps =
    Gift_rng.live_game_steps ~log ~reset_mode:t.config.rng_reset_mode
      ?persistence plan target
  in
  let r =
    Gift_rng.run steps ~attempts:plan.attempts
      ~party:(Party_roster.size !(t.party))
  in
  if r.end_ = Gift_rng.Shiny then
    t.party := Party_roster.add !(t.party) plan.species;
  log (Gift_rng.message r);
  Option.iter
    (fun code -> Menu_input.fail code (Gift_rng.message r))
    (Gift_rng.failure_code r.end_)

let gift_rng t (_ : Pokemon_engine.Plan.event) args =
  let options = t.config.program_options in
  if not (Non_shiny_rng.is_shiny options) then
    let* species, dialog, prize_row = Gift_rng.decode_non_shiny ~options args in
    Menu_input.run (Non_shiny_rng.run_gift t ~species ~dialog ~prize_row)
  else
    let default_frame_model = t.config.default_frame_model in
    let* fallback =
      load_wild_rng_fallback ?console_id:t.config.console_id options
    in
    let* plan = Gift_rng.decode ~options ~fallback ~default_frame_model args in
    let* plan, persistence =
      apply_switch_calibration t ~frame_model:plan.frame_model
        ~apply:Gift_rng.apply_calibration
        ~press_sequence:(Gift_dialog.press_sequence plan.dialog)
        plan
    in
    Menu_input.run (run_gift_rng t ?persistence plan)

(* A shiny parked at turn 1: left there for a person, or a roamer's fled so
   the save keeps it roaming ({!Roamer_hunt}). *)
let park ~log ~roamer steps ~attempts ~party =
  let parked =
    match roamer with
    | None -> Shiny_park.run steps ~attempts ~party
    | Some _ ->
        Roamer_hunt.run steps
          ~leave:(Roamer_hunt.leave_battle ~log)
          ~attempts ~party
  in
  match parked with
  | Ok line -> log line
  | Error reason -> Menu_input.fail "static_rng_park_failed" reason

let run_static_rng t ?persistence ?roamer (plan : Static_rng.plan) () =
  let log = t.config.log in
  let target =
    let csf_offset = Rng_miss_calibration.saved_csf persistence in
    let advance_parity = Rng_miss_calibration.locked_parity persistence in
    match Static_rng.target ?advance_parity ?csf_offset plan with
    | Ok target -> target
    | Error e -> Menu_input.fail "static_rng_no_target" e
  in
  let reset_mode = t.config.rng_reset_mode in
  let steps =
    match roamer with
    | None ->
        Static_rng.live_calibrated_game_steps ~log ~reset_mode ?persistence plan
          target
    | Some config ->
        Roamer_search.live_calibrated_game_steps ~log ~reset_mode ?persistence
          config plan target
  in
  let party = Party_roster.size !(t.party) in
  if plan.park_on_shiny then
    park ~log ~roamer steps ~attempts:plan.attempts ~party
  else
    let r = Static_rng.run steps ~attempts:plan.attempts plan.capture ~party in
    Option.iter (fun c -> t.party := Capture.party_after !(t.party) c) r.capture;
    log (Static_rng.message r);
    let repeats = Wild_rng.needs_takeover r.end_ in
    Option.iter
      (fun code -> Menu_input.fail ~repeats code (Static_rng.message r))
      (Static_rng.failure_code r.end_)

let static_rng ?ball_held t (_ : Pokemon_engine.Plan.event) args =
  let ( let* ) = Result.bind in
  let options = t.config.program_options in
  let default_frame_model = t.config.default_frame_model in
  let* fallback =
    load_wild_rng_fallback ?console_id:t.config.console_id options
  in
  let* plan = Static_rng.decode ~options ~fallback ~default_frame_model args in
  let* roamer =
    if Static_encounter_presses.roaming plan.trigger then
      Result.map Option.some
        (Roamer_search.config
           ~fly:(Checkpoint_walks.checkpoint_fly_game_steps t)
           ~options args)
    else Ok None
  in
  let* plan, persistence =
    apply_switch_calibration t ~frame_model:plan.frame_model
      ~apply:Static_rng.apply_calibration
      ~press_sequence:(Static_rng.press_sequence plan.trigger)
      plan
  in
  let* () = check_ball ?ball_held t (Static_rng.named_ball plan) in
  Menu_input.run (run_static_rng t ?persistence ?roamer plan)

let roamer_catch t (_ : Pokemon_engine.Plan.event) args =
  let options = t.config.program_options in
  let* plan = Roamer_catch_plan.decode ~options args in
  let* fly_slot =
    Fly_args.run_slot (Checkpoint_walks.checkpoint_fly_game_steps t) options
  in
  let species = Capture_plan.target_name plan.capture.target in
  let steps =
    Roamer_catch_steps.make ~log:t.config.log
      ~reset_mode:t.config.rng_reset_mode ~fly_slot ~species
  in
  Menu_input.run (fun () ->
      Menu_input.raise_error
        (Roamer_catch.run steps plan ~party:(Party_roster.size !(t.party)));
      t.party := Party_roster.add !(t.party) species)

let run_egg_rng t ?persistence (plan : Egg_rng_plan.plan) () =
  let log = t.config.log in
  let steps_for =
    Egg_pickup_reaim.live_game_steps ~log ~reset_mode:t.config.rng_reset_mode
      persistence
  in
  let party = Party_roster.size !(t.party) in
  let r =
    match Egg_pickup_reaim.run ~log ~steps_for plan ~party with
    | Ok r -> r
    | Error e -> Menu_input.fail "egg_rng_no_target" e
  in
  if r.end_ = Egg_rng.Shiny then
    t.party := Party_roster.add !(t.party) plan.species;
  log (Egg_rng.message r);
  Option.iter
    (fun code -> Menu_input.fail code (Egg_rng.message r))
    (Egg_rng.failure_code r.end_)

let egg_rng t (_ : Pokemon_engine.Plan.event) args =
  let options = t.config.program_options in
  let default_frame_model = t.config.default_frame_model in
  let* fallback =
    load_wild_rng_fallback ?console_id:t.config.console_id options
  in
  let* plan =
    Egg_rng_plan.decode ~options ~fallback ~default_frame_model args
  in
  let* plan, persistence =
    apply_switch_calibration t ~frame_model:plan.frame_model
      ~apply:Egg_rng_plan.apply_calibration ~press_sequence:Static_talk plan
  in
  let plan = Egg_held_handoff.aim ~log:t.config.log ~options persistence plan in
  Menu_input.run (run_egg_rng t ?persistence plan)

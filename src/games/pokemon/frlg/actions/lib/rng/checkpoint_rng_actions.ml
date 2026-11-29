open Checkpoint_state
module Failure = Pokemon_engine.Failure

(* The wild RNG catch ({!Wild_rng}): the target searched for, then either the
   legacy throw-only capture or optional visual shiny detection + policy catch
   ({!Battle_catch_steps}), and finally the summary's star. *)
let run_wild_rng t (plan : Wild_rng_plan.t) () =
  let log = t.config.log in
  let target =
    match Wild_rng_plan.target plan with
    | Ok target -> target
    | Error e -> Menu_input.fail "wild_rng_no_target" e
  in
  let game_steps =
    Wild_rng_steps.live_calibrated_game_steps ~log
      ~reset_mode:t.config.rng_reset_mode plan target
  in
  let r =
    Wild_rng.run game_steps plan.capture ~party:(Party_roster.size !(t.party))
  in
  Option.iter (fun c -> t.party := Capture.party_after !(t.party) c) r.capture;
  log (Wild_rng.message r);
  Option.iter
    (fun code -> Menu_input.fail code (Wild_rng.message r))
    (Wild_rng.failure_code r.end_)

let apply_switch_calibration ~frame_model ~apply plan =
  if frame_model <> "switch" then Ok plan
  else
    Frlg_rng.Switch_rng_calibration.load_console ()
    |> Result.map_error (Failure.cause ~repeats:true "bad_args")
    |> Result.map (function Some entry -> apply entry plan | None -> plan)

let load_wild_rng_fallback options =
  match (Run_options.int options "tid", Run_options.int options "sid") with
  | Some _, Some _ -> Ok Wild_rng_plan.no_trainer_ids
  | _ ->
      Wild_rng_plan.load_trainer_ids ()
      |> Result.map_error (Failure.cause ~repeats:true "bad_args")

let wild_rng t (_ : Pokemon_engine.Plan.event) args =
  let ( let* ) = Result.bind in
  let options = t.config.program_options in
  let default_frame_model = t.config.default_frame_model in
  let* fallback = load_wild_rng_fallback options in
  let* plan =
    Wild_rng_plan.decode ~options ~fallback ~default_frame_model args
  in
  let* plan =
    apply_switch_calibration ~frame_model:plan.frame_model
      ~apply:Wild_rng_plan.apply_calibration plan
  in
  Menu_input.run (run_wild_rng t plan)

let run_gift_rng t (plan : Gift_rng.plan) () =
  let log = t.config.log in
  let target =
    match Gift_rng.target plan with
    | Ok target -> target
    | Error e -> Menu_input.fail "gift_rng_no_target" e
  in
  let steps =
    Gift_rng.live_game_steps ~log ~reset_mode:t.config.rng_reset_mode plan
      target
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
  let ( let* ) = Result.bind in
  let options = t.config.program_options in
  let default_frame_model = t.config.default_frame_model in
  let* fallback = load_wild_rng_fallback options in
  let* plan = Gift_rng.decode ~options ~fallback ~default_frame_model args in
  let* plan =
    apply_switch_calibration ~frame_model:plan.frame_model
      ~apply:Gift_rng.apply_calibration plan
  in
  Menu_input.run (run_gift_rng t plan)

let run_static_rng t (plan : Static_rng.plan) () =
  let log = t.config.log in
  let target =
    match Static_rng.target plan with
    | Ok target -> target
    | Error e -> Menu_input.fail "static_rng_no_target" e
  in
  let steps =
    Static_rng.live_calibrated_game_steps ~log
      ~reset_mode:t.config.rng_reset_mode plan target
  in
  if plan.park_on_shiny then
    match
      Static_rng.park_shiny steps ~attempts:plan.attempts
        ~party:(Party_roster.size !(t.party))
    with
    | Ok line -> log line
    | Error reason -> Menu_input.fail "static_rng_park_failed" reason
  else
    let r =
      Static_rng.run steps ~attempts:plan.attempts plan.capture
        ~party:(Party_roster.size !(t.party))
    in
    Option.iter (fun c -> t.party := Capture.party_after !(t.party) c) r.capture;
    log (Static_rng.message r);
    Option.iter
      (fun code -> Menu_input.fail code (Static_rng.message r))
      (Static_rng.failure_code r.end_)

let static_rng t (_ : Pokemon_engine.Plan.event) args =
  let ( let* ) = Result.bind in
  let options = t.config.program_options in
  let default_frame_model = t.config.default_frame_model in
  let* fallback = load_wild_rng_fallback options in
  let* plan = Static_rng.decode ~options ~fallback ~default_frame_model args in
  let* plan =
    apply_switch_calibration ~frame_model:plan.frame_model
      ~apply:Static_rng.apply_calibration plan
  in
  Menu_input.run (run_static_rng t plan)

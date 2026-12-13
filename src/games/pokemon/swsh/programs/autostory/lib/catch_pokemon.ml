module Catch_runner = Pokemon_catch.Catch_runner
module Catch_state = Pokemon_catch.Catch_state
module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = Mash_control.screen
type game_steps = Mash_control.game_steps

let mash_release_ms = 250
let ball_shortcut_ms = 700
let ball_confirm_ms = 500
let ball_menu_timeout_ms = 1_500
let probe_x_release_ms = 550
let close_timeout_ms = 4_000
let quiet_wait_ms = 300
let quiet_before_x = 3
let max_idle_before_battle = 12

type loop_state = {
  mutable balls_thrown : int;
  mutable talked : bool;
  mutable last_failure : Failure.cause option;
}

let input (steps : game_steps) : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let fail state code message =
  state.last_failure <- Some (Failure.cause code message);
  Error message

let ball_only_policy ~max_balls : Catch_state.policy =
  {
    status_setter = None;
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper = None;
    wall = None;
    ball_name = "Poke Ball";
    fallback_ball = None;
    max_balls;
    foe_hp_target = 1.0;
    foe_hp_rechip = 1.0;
    reapply_status = false;
    max_turns = max_balls;
    send_in_order = [];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
  }

let observed_action_menu state =
  Catch_runner.Action_menu
    (Catch_state.observed ~turn:state.balls_thrown ~active_slot:1
       ~active_hp_ratio:None ~foe_hp_ratio:None ~foe_status:None
       ~balls_thrown:state.balls_thrown)

let close_menu steps state =
  let inp = input steps in
  Input.press inp Wire.B probe_x_release_ms;
  if Input.wait_for inp ~timeout_ms:close_timeout_ms (fun s -> not s.main_menu)
  then Ok ()
  else fail state "menu_not_closed" "B did not close SwSh menu"

let throw_ball steps state ball_num =
  let inp = input steps in
  steps.log (Printf.sprintf "SwSh catch: throwing Poke Ball %d" ball_num);
  Input.press inp Wire.X ball_shortcut_ms;
  let left_menu =
    Input.wait_for inp ~timeout_ms:ball_menu_timeout_ms (fun s ->
        Option.is_none s.battle_slot)
  in
  if not left_menu then
    fail state "ball_menu_not_open"
      "X did not open the SwSh battle Poke Ball shortcut"
  else (
    Input.press inp Wire.A ball_confirm_ms;
    Input.press inp Wire.A ball_confirm_ms;
    Ok ())

let caught_event : Catch_runner.event = Catch_runner.Caught

let probe_overworld_after_throw (steps : game_steps) inp state =
  Input.press inp Wire.X probe_x_release_ms;
  if (steps.read_screen ()).main_menu then
    Result.map (fun () -> `Event caught_event) (close_menu steps state)
  else (
    Input.press inp Wire.B mash_release_ms;
    state.talked <- true;
    Ok (`Continue 0))

let advance_quiet steps inp state quiet =
  if state.balls_thrown > 0 && quiet >= quiet_before_x then
    probe_overworld_after_throw steps inp state
  else if state.balls_thrown = 0 && quiet >= max_idle_before_battle then
    fail state "no_encounter" "Wild battle did not start before catching"
  else if state.balls_thrown = 0 && (not state.talked) && quiet = quiet_before_x
  then (
    Input.press inp Wire.A mash_release_ms;
    state.talked <- true;
    Ok (`Continue (quiet + 1)))
  else (
    Input.wait inp quiet_wait_ms;
    Ok (`Continue (quiet + 1)))

let poll_screen (steps : game_steps) inp state ~deadline =
  let rec loop quiet =
    let s = steps.read_screen () in
    if s.main_menu && state.balls_thrown > 0 then
      Result.map (fun () -> caught_event) (close_menu steps state)
    else if steps.now () >= deadline then
      fail state "catch_timeout"
        "SwSh did not finish catching the wild Pokemon within timeout"
    else if Option.is_some s.battle_slot then Ok (observed_action_menu state)
    else if s.dialog <> No_dialog || s.fade <> None then (
      let btn = if state.balls_thrown = 0 then Wire.A else Wire.B in
      Input.press inp btn mash_release_ms;
      loop 0)
    else
      match advance_quiet steps inp state quiet with
      | Error _ as err -> err
      | Ok (`Event ev) -> Ok ev
      | Ok (`Continue next_quiet) -> loop next_quiet
  in
  loop 0

let execute_throw steps state =
  Result.map
    (fun () ->
      state.balls_thrown <- state.balls_thrown + 1;
      state.talked <- true;
      Catch_runner.Done)
    (throw_ball steps state (state.balls_thrown + 1))

let execute_command steps state = function
  | Catch_state.Throw_ball _ -> execute_throw steps state
  | cmd ->
      fail state "unexpected_command"
        ("SwSh story catch does not support: "
        ^ Catch_state.describe_command cmd)

let send_in_unsupported state _slot =
  fail state "unsupported_send_in"
    "SwSh story catch does not support forced switches"

let swsh_catch_steps steps state ~deadline : Catch_runner.game_steps =
  let inp = input steps in
  {
    next_event = (fun () -> poll_screen steps inp state ~deadline);
    execute = execute_command steps state;
    send_in = send_in_unsupported state;
  }

let outcome_result state = function
  | Catch_runner.Caught _ -> Ok ()
  | No_balls _ | Paused _ ->
      Error
        (Failure.cause "out_of_balls"
           "Reached max_balls while catching the wild Pokemon")
  | Foe_ended _ | Foe_fainted _ | Got_away _ ->
      Error
        (Failure.cause "catch_failed"
           "Wild battle ended before the Pokemon was caught")
  | Failed { reason; _ } -> (
      match state.last_failure with
      | Some cause -> Error cause
      | None -> Error (Failure.cause "catch_failed" reason))

let run (steps : game_steps) ~max_balls ~timeout_ms =
  let deadline = steps.now () +. float_of_int timeout_ms in
  let state = { balls_thrown = 0; talked = false; last_failure = None } in
  let runner_steps = swsh_catch_steps steps state ~deadline in
  let policy = ball_only_policy ~max_balls in
  Catch_runner.run ~log:steps.log runner_steps policy |> outcome_result state

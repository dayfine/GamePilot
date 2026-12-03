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

let input (steps : game_steps) : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let close_menu steps =
  let inp = input steps in
  Input.press inp Wire.B probe_x_release_ms;
  if Input.wait_for inp ~timeout_ms:close_timeout_ms (fun s -> not s.main_menu)
  then Ok ()
  else Error (Failure.cause "menu_not_closed" "B did not close SwSh menu")

let throw_ball steps ball_num =
  let inp = input steps in
  steps.log (Printf.sprintf "SwSh catch: throwing Poke Ball %d" ball_num);
  Input.press inp Wire.X ball_shortcut_ms;
  let left_menu =
    Input.wait_for inp ~timeout_ms:ball_menu_timeout_ms (fun s ->
        Option.is_none s.battle_slot)
  in
  if not left_menu then
    Error
      (Failure.cause "ball_menu_not_open"
         "X did not open the SwSh battle Poke Ball shortcut")
  else (
    Input.press inp Wire.A ball_confirm_ms;
    Input.press inp Wire.A ball_confirm_ms;
    Ok ())

let handle_battle steps ~max_balls ~balls_thrown =
  if balls_thrown >= max_balls then
    Error
      (Failure.cause "out_of_balls"
         "Reached max_balls while catching the wild Pokemon")
  else throw_ball steps (balls_thrown + 1)

let probe_overworld_after_throw (steps : game_steps) inp =
  Input.press inp Wire.X probe_x_release_ms;
  if (steps.read_screen ()).main_menu then
    Result.map (fun () -> true) (close_menu steps)
  else (
    Input.press inp Wire.B mash_release_ms;
    Ok false)

let run steps ~max_balls ~timeout_ms =
  let inp = input steps in
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec loop ~balls_thrown ~talked ~quiet =
    let s = steps.read_screen () in
    if s.main_menu && balls_thrown > 0 then close_menu steps
    else if steps.now () >= deadline then
      Error
        (Failure.cause "catch_timeout"
           "SwSh did not finish catching the wild Pokemon within timeout")
    else if Option.is_some s.battle_slot then
      match handle_battle steps ~max_balls ~balls_thrown with
      | Error _ as err -> err
      | Ok () -> loop ~balls_thrown:(balls_thrown + 1) ~talked:true ~quiet:0
    else if s.dialog <> No_dialog || s.fade <> None then (
      let btn = if balls_thrown = 0 then Wire.A else Wire.B in
      Input.press inp btn mash_release_ms;
      loop ~balls_thrown ~talked ~quiet:0)
    else if balls_thrown > 0 && quiet >= quiet_before_x then
      match probe_overworld_after_throw steps inp with
      | Error _ as err -> err
      | Ok true -> Ok ()
      | Ok false -> loop ~balls_thrown ~talked:true ~quiet:0
    else if balls_thrown = 0 && quiet >= max_idle_before_battle then
      Error
        (Failure.cause "no_encounter"
           "Wild battle did not start before catching")
    else if balls_thrown = 0 && (not talked) && quiet = quiet_before_x then (
      Input.press inp Wire.A mash_release_ms;
      loop ~balls_thrown ~talked:true ~quiet:(quiet + 1))
    else (
      Input.wait inp quiet_wait_ms;
      loop ~balls_thrown ~talked ~quiet:(quiet + 1))
  in
  loop ~balls_thrown:0 ~talked:false ~quiet:0

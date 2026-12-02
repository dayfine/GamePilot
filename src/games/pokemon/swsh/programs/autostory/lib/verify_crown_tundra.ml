module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = {
  main_menu : bool;
  dialog : Swsh_readers.Dialog_box.t;
  station_menu : bool;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let talk_release_ms = 1_000
let cancel_release_ms = 450
let idle_wait_ms = 300
let max_cancel_presses = 6
let max_idle_ticks = 10

let input (steps : game_steps) : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let cancel_to_overworld steps =
  let inp = input steps in
  let rec loop n =
    let s = steps.read_screen () in
    if (not s.station_menu) && s.dialog = No_dialog then (
      Input.wait inp cancel_release_ms;
      Ok ())
    else if n >= max_cancel_presses then
      Error
        (Failure.cause "station_menu_stuck"
           "B did not close the Wedgehurst Station destination menu")
    else (
      Input.press inp Wire.B cancel_release_ms;
      loop (n + 1))
  in
  loop 0

let wait_for_menu steps ~timeout_ms =
  let inp = input steps in
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec loop ~talked ~idle =
    let s = steps.read_screen () in
    if s.station_menu then Ok ()
    else if steps.now () >= deadline then
      Error
        (Failure.cause "crown_tundra_not_shown"
           "Crown Tundra Station destination menu did not appear")
    else if s.dialog <> No_dialog then (
      Input.press inp Wire.A talk_release_ms;
      loop ~talked:true ~idle:0)
    else if not talked then (
      Input.press inp Wire.A talk_release_ms;
      loop ~talked:true ~idle:0)
    else if idle >= max_idle_ticks then
      Error
        (Failure.cause "attendant_no_dialog"
           "Wedgehurst Station attendant did not open a dialog")
    else (
      Input.wait inp idle_wait_ms;
      loop ~talked ~idle:(idle + 1))
  in
  loop ~talked:false ~idle:0

let run steps ~timeout_ms =
  match wait_for_menu steps ~timeout_ms with
  | Error _ as err -> err
  | Ok () ->
      steps.log
        "SwSh DLC check: observed Crown Tundra Station in destination menu.";
      cancel_to_overworld steps

let board steps ~timeout_ms =
  match wait_for_menu steps ~timeout_ms with
  | Error _ as err -> err
  | Ok () ->
      let inp = input steps in
      steps.log
        "SwSh DLC: observed Crown Tundra Station; boarding train to Crown \
         Tundra.";
      Input.press inp Wire.Down cancel_release_ms;
      Input.press inp Wire.A talk_release_ms;
      Ok ()

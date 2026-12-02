module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = {
  main_menu : bool;
  battle_menu : bool;
  dialog : Swsh_readers.Dialog_box.t;
  fade : Swsh_readers.Fade.t;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let mash_release_ms = 250
let probe_x_release_ms = 550
let close_timeout_ms = 4_000
let quiet_before_x = 2
let quiet_wait_ms = 300

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let close_menu steps =
  let inp = input steps in
  Input.press inp Wire.B probe_x_release_ms;
  if Input.wait_for inp ~timeout_ms:close_timeout_ms (fun s -> not s.main_menu)
  then Ok ()
  else Error (Failure.cause "menu_not_closed" "B did not close SwSh menu")

let mash_button ~b_after_a = if b_after_a then Wire.B else Wire.A

let nudge_stuck inp ~btn ~nudges =
  if nudges mod 2 = 1 then (
    Input.press inp Wire.B mash_release_ms;
    Input.press inp Wire.Down mash_release_ms;
    Input.press inp Wire.A mash_release_ms)
  else Input.press inp btn mash_release_ms

let mash_until_overworld steps ~b_after_a ~timeout_ms =
  let inp = input steps in
  let btn = mash_button ~b_after_a in
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec loop ~quiet ~nudges =
    let s = steps.read_screen () in
    if s.main_menu then close_menu steps
    else if steps.now () >= deadline then
      Error
        (Failure.cause "mash_timeout"
           "SwSh did not reach free overworld control within timeout")
    else if s.battle_menu then (
      Input.press inp Wire.A mash_release_ms;
      loop ~quiet:0 ~nudges:0)
    else if s.dialog <> No_dialog || s.fade <> None then (
      Input.press inp btn mash_release_ms;
      loop ~quiet:0 ~nudges)
    else if quiet >= quiet_before_x then (
      Input.press inp Wire.X probe_x_release_ms;
      if (steps.read_screen ()).main_menu then close_menu steps
      else (
        (* Not free control yet (move-select, faint-switch party screen, or cutscene). *)
        nudge_stuck inp ~btn ~nudges;
        loop ~quiet:0 ~nudges:(nudges + 1)))
    else (
      Input.wait inp quiet_wait_ms;
      loop ~quiet:(quiet + 1) ~nudges)
  in
  loop ~quiet:0 ~nudges:0

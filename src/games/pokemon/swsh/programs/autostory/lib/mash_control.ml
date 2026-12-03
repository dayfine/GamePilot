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
  close_menu : unit -> (unit, Engine_run.Failure.cause) result;
  now : unit -> float;
  log : string -> unit;
}

let mash_release_ms = 250
let probe_x_release_ms = 550
let quiet_before_x = 2
let quiet_wait_ms = 300

(* Recovery counts are in failed [X] overworld-probes: each probe runs after
   [quiet_before_x] quiet reads and costs ~1.4 s, so 6 probes ≈ 8–9 s before
   sending recovery inputs. *)
let probes_before_recovery = 6
let recovery_cycle_probes = 4
let recovery_b_step = 2

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let mash_button ~b_after_a = if b_after_a then Wire.B else Wire.A

(* Wait [probes_before_recovery] failed X-probes before trying recovery inputs,
   then cycle over [recovery_cycle_probes] probes: step 0 sends [Down -> A],
   step [recovery_b_step] sends [B], and the other steps send plain [btn].
   Pressing [B] before [Down -> A] backed out of battle move-select into a
   Pokémon swap loop. *)
let nudge_stuck inp ~btn ~nudges =
  let step = (nudges - probes_before_recovery) mod recovery_cycle_probes in
  if nudges < probes_before_recovery then Input.press inp btn mash_release_ms
  else if step = 0 then (
    Input.press inp Wire.Down mash_release_ms;
    Input.press inp Wire.A mash_release_ms)
  else if step = recovery_b_step then Input.press inp Wire.B mash_release_ms
  else Input.press inp btn mash_release_ms

let mash_until_overworld steps ~b_after_a ~timeout_ms =
  let inp = input steps in
  let btn = mash_button ~b_after_a in
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec loop ~quiet ~nudges =
    let s = steps.read_screen () in
    if s.main_menu then steps.close_menu ()
    else if steps.now () >= deadline then
      Error
        (Failure.cause "mash_timeout"
           "SwSh did not reach free overworld control within timeout")
    else if s.battle_menu then (
      Input.press inp Wire.A mash_release_ms;
      loop ~quiet:0 ~nudges:0)
    else if s.dialog <> No_dialog || s.fade <> None then (
      (* Reset [nudges] on dialog or fade so cutscene ticks do not accumulate
         and open Pokémon Summary right as battle or free control begins. *)
      Input.press inp btn mash_release_ms;
      loop ~quiet:0 ~nudges:0)
    else if quiet >= quiet_before_x then (
      Input.press inp Wire.X probe_x_release_ms;
      if (steps.read_screen ()).main_menu then steps.close_menu ()
      else (
        (* Not free control yet (move-select, faint-switch party screen, or cutscene). *)
        nudge_stuck inp ~btn ~nudges;
        loop ~quiet:0 ~nudges:(nudges + 1)))
    else (
      Input.wait inp quiet_wait_ms;
      loop ~quiet:(quiet + 1) ~nudges)
  in
  loop ~quiet:0 ~nudges:0

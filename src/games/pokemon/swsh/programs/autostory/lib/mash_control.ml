module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = {
  main_menu : bool;
  battle_slot : int option;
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
   [quiet_before_x] quiet reads and costs ~1.8 s, so 6 probes ≈ 11 s before
   sending recovery inputs. *)
let probes_before_recovery = 6
let recovery_cycle_probes = 4
let recovery_b_step = 2
let max_move_select_nudges = 3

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

let fight_slot = 0
let run_slot = 3
let max_flee_tries = 2
let move_menu_timeout_ms = 1_500
let move_menu_settle_ms = 300
let move_step_ms = 300

let open_move_three inp =
  Input.press inp Wire.A mash_release_ms;
  let opened =
    Input.wait_for inp ~timeout_ms:move_menu_timeout_ms (fun s ->
        Option.is_none s.battle_slot)
  in
  if not opened then false
  else (
    Input.wait inp move_menu_settle_ms;
    Input.press inp Wire.Down move_step_ms;
    Input.press inp Wire.Down move_step_ms;
    Input.press inp Wire.A mash_release_ms;
    true)

let slot_nav_button ~slot ~target =
  if slot = target then Wire.A
  else if target = run_slot && slot = fight_slot then Wire.Up
  else if target = fight_slot && slot = run_slot then Wire.Down
  else if slot < target then Wire.Down
  else Wire.Up

let step_toward_slot inp ~slot ~target ~picked_move =
  if slot = target && target = fight_slot && not picked_move then
    open_move_three inp
  else (
    Input.press inp (slot_nav_button ~slot ~target) mash_release_ms;
    picked_move)

let handle_battle_slot inp ~flee ~slot ~flee_tries ~picked_move =
  let want_run = flee && flee_tries < max_flee_tries in
  let target = if want_run then run_slot else fight_slot in
  let picked_move = step_toward_slot inp ~slot ~target ~picked_move in
  let flee_tries =
    if want_run && slot = run_slot then flee_tries + 1 else flee_tries
  in
  (flee_tries, picked_move)

type mash_state = {
  quiet : int;
  nudges : int;
  flee_tries : int;
  picked_move : bool;
  dialog_reads : int;
      (** Dialog or fade reads since the last A sent to the move list. *)
  refusals : int;
      (** A presses on a move in a row, each answered by a short dialog and the
          move list again, with no battle menu between. *)
}

(* A move out of PP: A on it brings up one short "no PP left" box and the
   move list comes straight back, so the next A lands on the same move. A real
   turn, however short (a one-hit KO), ends on the battle menu, which clears
   the count ([on_battle_menu]); a refusal is also at most [max_dialog_reads]
   reads. After [before_next_move] such refusals in a row, Down moves the list's
   cursor (which starts on the move used last) to the next move before A;
   refused again, it goes on down, round all four. *)
type refusal_rule = { max_dialog_reads : int; before_next_move : int }

let refusal_rule = { max_dialog_reads = 2; before_next_move = 2 }

let refusals_after state =
  if state.dialog_reads = 0 then state.refusals
  else if state.dialog_reads <= refusal_rule.max_dialog_reads then
    state.refusals + 1
  else 0

let press_move steps inp state =
  let refusals = refusals_after state in
  if refusals >= refusal_rule.before_next_move then (
    steps.log
      "SwSh battle: A on the move did nothing (no PP left?): Down to the next \
       move.";
    Input.press inp Wire.Down mash_release_ms;
    Input.press inp Wire.A mash_release_ms;
    { state with refusals = 0; dialog_reads = 0 })
  else (
    Input.press inp Wire.A mash_release_ms;
    { state with refusals; dialog_reads = 0 })

(* After picking a move, suppress [nudge_stuck] for the first
   [max_move_select_nudges] quiet probes so Turn 1 move-select does not drift
   with [Down; A] (but see [press_move] for a move out of PP), then allow
   [nudge_stuck] to recover a faint-switch party screen. *)
let nudge_after_failed_probe steps inp ~btn state =
  if state.picked_move && state.nudges < max_move_select_nudges then
    press_move steps inp state
  else (
    nudge_stuck inp ~btn ~nudges:state.nudges;
    state)

type step_outcome =
  | Done of (unit, Failure.cause) result
  | Continue of mash_state

let finish_at_overworld steps ~stop_at_battle =
  match steps.close_menu () with
  | Ok () when stop_at_battle ->
      Error
        (Failure.cause "battle_not_started"
           "Overworld control returned before the battle menu appeared")
  | result -> result

(* Right after a cutscene the X menu can take ~700 ms to draw, past the first
   read; an A sent then picks the Pokédex. A probe that sees nothing looks once
   more before nudging. *)
let menu_late_look_ms = 400

let probe_screen steps inp ~stop_at_battle =
  let answered (s : screen) =
    s.main_menu || (stop_at_battle && Option.is_some s.battle_slot)
  in
  let screen = steps.read_screen () in
  if answered screen then screen
  else (
    Input.wait inp menu_late_look_ms;
    steps.read_screen ())

let probe_overworld steps inp ~stop_at_battle ~btn state =
  Input.press inp Wire.X probe_x_release_ms;
  let screen = probe_screen steps inp ~stop_at_battle in
  if screen.main_menu then Done (finish_at_overworld steps ~stop_at_battle)
  else if stop_at_battle && Option.is_some screen.battle_slot then Done (Ok ())
  else
    (* Not free control yet (move-select, faint-switch party screen, or cutscene). *)
    let state = nudge_after_failed_probe steps inp ~btn state in
    Continue { state with quiet = 0; nudges = state.nudges + 1 }

let on_battle_menu inp ~flee ~slot state =
  let flee_tries, picked_move =
    handle_battle_slot inp ~flee ~slot ~flee_tries:state.flee_tries
      ~picked_move:state.picked_move
  in
  (* The battle menu means a turn went on: no A on a move was refused. *)
  {
    quiet = 0;
    nudges = 0;
    flee_tries;
    picked_move;
    dialog_reads = 0;
    refusals = 0;
  }

let control_free steps =
  let inp = input steps in
  Input.press inp Wire.X probe_x_release_ms;
  let screen = probe_screen steps inp ~stop_at_battle:false in
  if screen.main_menu then Result.map (fun () -> true) (steps.close_menu ())
  else Ok false

let step_screen steps inp ~flee ~stop_at_battle ~btn state (s : screen) =
  match s.battle_slot with
  | Some _ when stop_at_battle -> Done (Ok ())
  | Some slot -> Continue (on_battle_menu inp ~flee ~slot state)
  | None when s.dialog <> No_dialog || s.fade <> None ->
      (* Reset [nudges] on dialog or fade so cutscene ticks do not accumulate
         and open Pokémon Summary right as battle or free control begins. *)
      Input.press inp btn mash_release_ms;
      Continue
        {
          state with
          quiet = 0;
          nudges = 0;
          dialog_reads = state.dialog_reads + 1;
        }
  | None when state.quiet >= quiet_before_x ->
      probe_overworld steps inp ~stop_at_battle ~btn state
  | None ->
      Input.wait inp quiet_wait_ms;
      Continue { state with quiet = state.quiet + 1 }

let mash ~flee ~stop_at_battle steps ~b_after_a ~timeout_ms =
  let inp = input steps in
  let btn = mash_button ~b_after_a in
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec loop state =
    let s = steps.read_screen () in
    if s.main_menu then finish_at_overworld steps ~stop_at_battle
    else if steps.now () >= deadline then
      Error
        (Failure.cause "mash_timeout"
           "SwSh did not reach free overworld control within timeout")
    else
      match step_screen steps inp ~flee ~stop_at_battle ~btn state s with
      | Done result -> result
      | Continue next -> loop next
  in
  loop
    {
      quiet = 0;
      nudges = 0;
      flee_tries = 0;
      picked_move = false;
      dialog_reads = 0;
      refusals = 0;
    }

let mash_until_overworld ?(flee = false) steps ~b_after_a ~timeout_ms =
  mash ~flee ~stop_at_battle:false steps ~b_after_a ~timeout_ms

let mash_until_battle steps ~b_after_a ~timeout_ms =
  mash ~flee:false ~stop_at_battle:true steps ~b_after_a ~timeout_ms

type talk_timing = { release_ms : int; open_timeout_ms : int }

let no_text_code = "talk_no_text"
let talk_timing = { release_ms = 400; open_timeout_ms = 2_500 }

let mash_after_open ~until_battle ~open_timeout_ms steps ~timeout_ms ~missed =
  let opened =
    Input.wait_for (input steps) ~timeout_ms:open_timeout_ms (fun s ->
        s.dialog <> No_dialog || s.fade <> None)
  in
  if not opened then Error missed
  else if until_battle then mash_until_battle steps ~b_after_a:false ~timeout_ms
  else mash_until_overworld steps ~b_after_a:false ~timeout_ms

let talk ?(until_battle = false)
    ?(open_timeout_ms = talk_timing.open_timeout_ms) steps ~timeout_ms =
  Input.press (input steps) Wire.A talk_timing.release_ms;
  mash_after_open ~until_battle ~open_timeout_ms steps ~timeout_ms
    ~missed:(Failure.cause no_text_code "A did not open a dialog or scene")

let no_scene_code = "scene_no_text"

let await_scene ?(until_battle = false) ~open_timeout_ms steps ~timeout_ms =
  mash_after_open ~until_battle ~open_timeout_ms steps ~timeout_ms
    ~missed:(Failure.cause no_scene_code "no dialog or scene showed")

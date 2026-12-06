module Input = Sv_actions.Story_input

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

module Choice = Sv_actions.Walk_wild_battle_choice

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let fight_slot = 0
let run_slot = 3
let walk_battle_detect_ms = 12_000
let ride_battle_detect_ms = 20_000
let flee_limit_ms = 30_000

(* 02.20's verification (2026-12-06, Scarlet): a Lv15 Psyduck took Ember (not
   very effective) for more than 45 s of turns; 3 turns is the real bound. *)
let fight_limit_ms = 90_000
let ms_per_s = 1000
let fight_turn_limit = 3
let step_wait_ms = 400

let step_toward_run steps slot =
  if slot = run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

(* [after_fight]: fleeing at once presses A on dialog, as the walks always
   fled; after a fight, B, where A on a yes/no ("learn a new move?") could say
   yes, and B backs out of the move menu: 02.20's verification (2026-12-06,
   Scarlet) gave up a fight on its time limit there and waited out the flee's
   30 s. Fleeing at once never reads the move menu, so the recorded flee
   replays still match. *)
let flee_step steps ~after_fight s =
  match steps.read_battle_slot () with
  | Some slot -> step_toward_run steps slot
  | None ->
      if after_fight && Option.is_some (steps.read_move_slot ()) then
        Input.press steps.submit Wire.B
      else if s.dialog then
        Input.press steps.submit (if after_fight then Wire.B else Wire.A)
      else Input.wait steps.submit step_wait_ms

let rec flee_until_overworld steps ~after_fight ~deadline =
  let s = steps.read_screen () in
  if s.overworld then (
    steps.log "fled wild battle; back in the overworld.";
    Ok Map_walk.Battle_over)
  else if steps.now () >= deadline then
    Error
      (steps.failed "flee_failed"
         "could not flee wild battle back to the overworld within 30 s.")
  else (
    flee_step steps ~after_fight s;
    flee_until_overworld steps ~after_fight ~deadline)

let flee steps ~after_fight =
  flee_until_overworld steps ~after_fight
    ~deadline:(steps.now () +. float_of_int flee_limit_ms)

let step_toward_fight steps slot =
  if slot = fight_slot then Input.press steps.submit Wire.A
  else if slot = run_slot then Input.press steps.submit Wire.Down
  else Input.press steps.submit Wire.Up

(* One step of the fight that is not on the battle menu. *)
let fight_off_menu steps s =
  if Option.is_some (steps.read_move_slot ()) then
    Input.press steps.submit Wire.A
  else if s.dialog then Input.press steps.submit Wire.B
  else Input.wait steps.submit step_wait_ms

type fight = { turns : int; on_menu : bool; deadline : float }

let give_up steps reason =
  steps.log (reason ^ "; fleeing.");
  flee steps ~after_fight:true

let won steps f =
  steps.log
    (Printf.sprintf "won wild battle in %d turn(s); back in the overworld."
       f.turns);
  Ok Map_walk.Battle_over

(* The battle menu: a new turn when it has just come back. *)
let rec fight_on_menu steps f slot =
  let turns = if f.on_menu then f.turns else f.turns + 1 in
  if turns > fight_turn_limit then
    give_up steps
      (Printf.sprintf "wild battle not won in %d turns" fight_turn_limit)
  else (
    step_toward_fight steps slot;
    fight_until_overworld steps { f with turns; on_menu = true })

and fight_until_overworld steps f =
  let s = steps.read_screen () in
  if s.overworld then won steps f
  else if steps.now () >= f.deadline then
    give_up steps
      (Printf.sprintf "wild battle not won within %d s"
         (fight_limit_ms / ms_per_s))
  else
    match steps.read_battle_slot () with
    | Some slot -> fight_on_menu steps f slot
    | None ->
        fight_off_menu steps s;
        fight_until_overworld steps { f with on_menu = false }

let fight steps =
  fight_until_overworld steps
    {
      turns = 0;
      on_menu = false;
      deadline = steps.now () +. float_of_int fight_limit_ms;
    }

let battle steps ~(choice : Choice.t) =
  match choice with
  | Fight ->
      steps.log "wild battle interrupted the walk; fighting.";
      fight steps
  | Flee ->
      steps.log "wild battle interrupted the walk; fleeing.";
      flee steps ~after_fight:false

(* A dialog box with no battle menu by the deadline is a call, not a battle:
   02.21's console run (2026-12-06, Scarlet) rode into a Rotom Phone call
   ("Rotom Rotom Rotom...") south-west of Area One Central's Pokémon Center.
   B goes through it (never A: no answer is taken) until the overworld is
   back, for [call_limit_ms] at most, and the leg goes on. *)
let call_limit_ms = 60_000

let clear_call steps =
  steps.log "a call interrupted the walk; going through it with B.";
  let deadline = steps.now () +. float_of_int call_limit_ms in
  let rec go () =
    if (steps.read_screen ()).overworld then Ok Map_walk.Battle_over
    else if steps.now () >= deadline then
      Error (steps.failed "call_not_over" "the call did not end in 60 s.")
    else (
      Input.press steps.submit Wire.B;
      go ())
  in
  go ()

let rec resolve_non_overworld steps ~choice ~expect_talk ~deadline =
  let s = steps.read_screen () in
  if s.overworld then Ok Map_walk.Continue
  else if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if Option.is_some (steps.read_battle_slot ()) then battle steps ~choice
  else if steps.now () >= deadline && expect_talk then Ok Map_walk.Talk_started
  else if steps.now () >= deadline && s.dialog then clear_call steps
  else if steps.now () >= deadline then
    Error (steps.failed "flee_failed" "no battle menu after ride interrupt.")
  else (
    Input.wait steps.submit step_wait_ms;
    resolve_non_overworld steps ~choice ~expect_talk ~deadline)

let check_interrupt steps ~choice ~ride ~expect_talk () =
  let s = steps.read_screen () in
  if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if s.overworld then Ok Map_walk.Continue
  else
    let ms = if ride then ride_battle_detect_ms else walk_battle_detect_ms in
    resolve_non_overworld steps ~choice ~expect_talk
      ~deadline:(steps.now () +. float_of_int ms)

(* 02.19's saving pass (2026-12-06, Scarlet, night): a wild Pokémon started a
   battle after the last walk's dismount, and the end save's X presses opened
   the battle's ball wheel instead of the main menu. *)
let clear_watch_ms = 2_000
let clear_poll_ms = 250

let clear steps ~choice =
  Input.press steps.submit Wire.B;
  let deadline = steps.now () +. float_of_int clear_watch_ms in
  let rec watch () =
    if Option.is_some (steps.read_battle_slot ()) then
      Result.map ignore
        (check_interrupt steps ~choice ~ride:false ~expect_talk:false ())
    else if steps.now () >= deadline then
      Error (steps.failed "no_wild_battle" "no wild battle's menu in 2 s.")
    else (
      Input.wait steps.submit clear_poll_ms;
      watch ())
  in
  watch ()

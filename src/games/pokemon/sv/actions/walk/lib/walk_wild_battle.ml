module Input = Sv_actions.Story_input

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  level_up : Pokemon_battle.Level_up.game_steps;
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

(* Long enough for 3 slow turns: the turn count is the real bound. *)
let fight_limit_ms = 90_000
let ms_per_s = 1000
let fight_turn_limit = 3
let step_wait_ms = 400

(* B after this long on a screen no reader knows: it backs out of a move menu
   the reader misses and does nothing during a turn's animations. *)
let unknown_screen_ms = 5_000

let step_toward_run steps slot =
  if slot = run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

(* A flee whose Run brings the battle menu back [trapped_runs] times is
   trapped (a failed Run takes no turn), so it fights on with [trapped_move]
   (Tackle), in case the first move does not hurt this wild. *)
let trapped_runs = 3
let trapped_move = 2

let step_toward_move steps slot =
  if slot = trapped_move then Input.press steps.submit Wire.A
  else if slot < trapped_move then Input.press steps.submit Wire.Down
  else Input.press steps.submit Wire.Up

(* One step off the battle menu: [on_moves] on the move menu, B through
   dialog (A could answer yes to "learn a new move?") and unknown screens.
   Returns when a button was last pressed. *)
let off_menu steps s ~on_moves ~pressed_at =
  let unknown = steps.now () -. pressed_at >= float_of_int unknown_screen_ms in
  match steps.read_move_slot () with
  | Some _ -> Input.press steps.submit on_moves |> steps.now
  | None when s.dialog || unknown ->
      Input.press steps.submit Wire.B |> steps.now
  | None ->
      Input.wait steps.submit step_wait_ms;
      pressed_at

(* One step of a trapped fight: Fight on the battle menu, [trapped_move] on
   the move menu, B through the turn's lines. *)
let trapped_step steps s =
  match (steps.read_battle_slot (), steps.read_move_slot ()) with
  | Some 0, _ -> Input.press steps.submit Wire.A
  | Some _, _ -> Input.press steps.submit Wire.Up
  | None, Some slot -> step_toward_move steps slot
  | None, None ->
      if s.dialog then Input.press steps.submit Wire.B
      else Input.wait steps.submit step_wait_ms

let flee_timeout steps =
  Error
    (steps.failed "flee_failed"
       "could not flee wild battle back to the overworld within 30 s.")

let trapped_timeout steps =
  Error
    (steps.failed "trapped_fight_failed"
       (Printf.sprintf "a trapped wild battle did not end within %d s."
          (fight_limit_ms / ms_per_s)))

let rec fight_trapped steps ~deadline =
  let s = steps.read_screen () in
  if s.overworld then (
    steps.log "trapped wild battle over; back in the overworld.";
    Ok Map_walk.Battle_over)
  else if steps.now () >= deadline then trapped_timeout steps
  else (
    trapped_step steps s;
    fight_trapped steps ~deadline)

let trapped steps =
  steps.log "Run did not work 3 times (trapped?); fighting on with Tackle.";
  fight_trapped steps ~deadline:(steps.now () +. float_of_int fight_limit_ms)

(* [runs]: times the battle menu came back after a Run; [ran]: Run was
   pressed and the menu has not come back yet; [left]: the menu has gone since
   that Run, so a menu still on screen right after the press is not a return;
   [pressed_at]: when a button was last pressed. *)
type flee = {
  runs : int;
  ran : bool;
  left : bool;
  deadline : float;
  pressed_at : float;
}

let returned f = f.ran && f.left

let rec flee_until_overworld steps f =
  let s = steps.read_screen () in
  if s.overworld then (
    steps.log "fled wild battle; back in the overworld.";
    Ok Map_walk.Battle_over)
  else if steps.now () >= f.deadline then flee_timeout steps
  else
    match steps.read_battle_slot () with
    | Some slot -> flee_on_menu steps f slot
    | None ->
        let pressed_at =
          off_menu steps s ~on_moves:Wire.B ~pressed_at:f.pressed_at
        in
        flee_until_overworld steps { f with left = f.ran; pressed_at }

and flee_on_menu steps f slot =
  let runs = if returned f then f.runs + 1 else f.runs in
  if runs >= trapped_runs then trapped steps
  else (
    step_toward_run steps slot;
    let ran = slot = run_slot || (f.ran && not f.left) in
    flee_until_overworld steps
      { f with runs; ran; left = false; pressed_at = steps.now () })

let flee steps =
  flee_until_overworld steps
    {
      runs = 0;
      ran = false;
      left = false;
      deadline = steps.now () +. float_of_int flee_limit_ms;
      pressed_at = steps.now ();
    }

let step_toward_fight steps slot =
  if slot = fight_slot then Input.press steps.submit Wire.A
  else if slot = run_slot then Input.press steps.submit Wire.Down
  else Input.press steps.submit Wire.Up

type fight = {
  turns : int;
  on_menu : bool;
  deadline : float;
  pressed_at : float;
}

let give_up steps reason =
  steps.log (reason ^ "; fleeing.");
  flee steps

let after_steps steps : After_wild_win.game_steps =
  {
    read_screen = steps.read_screen;
    level_up = steps.level_up;
    submit = steps.submit;
    now = steps.now;
    failed = steps.failed;
    log = steps.log;
  }

let won steps f =
  steps.log
    (Printf.sprintf "won wild battle in %d turn(s); back in the overworld."
       f.turns);
  Result.map
    (fun () -> Map_walk.Battle_over)
    (After_wild_win.clear (after_steps steps))

(* The battle menu: a new turn when it has just come back. *)
let rec fight_on_menu steps f slot =
  let turns = if f.on_menu then f.turns else f.turns + 1 in
  if turns > fight_turn_limit then
    give_up steps
      (Printf.sprintf "wild battle not won in %d turns" fight_turn_limit)
  else (
    step_toward_fight steps slot;
    fight_until_overworld steps
      { f with turns; on_menu = true; pressed_at = steps.now () })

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
        let pressed_at =
          off_menu steps s ~on_moves:Wire.A ~pressed_at:f.pressed_at
        in
        fight_until_overworld steps { f with on_menu = false; pressed_at }

let fight steps =
  fight_until_overworld steps
    {
      turns = 0;
      on_menu = false;
      deadline = steps.now () +. float_of_int fight_limit_ms;
      pressed_at = steps.now ();
    }

let battle steps =
  steps.log "wild battle interrupted the walk; fighting.";
  fight steps

(* A dialog with no battle menu by the deadline is a Rotom Phone call: B goes
   through it (A could take an answer) until the overworld is back. *)
let call_limit_ms = 60_000

let call_timeout steps =
  Error
    (steps.failed "call_not_over"
       (Printf.sprintf "the call did not end in %d s." (call_limit_ms / ms_per_s)))

let clear_call steps =
  steps.log "a call interrupted the walk; going through it with B.";
  let deadline = steps.now () +. float_of_int call_limit_ms in
  let rec go () =
    if (steps.read_screen ()).overworld then Ok Map_walk.Battle_over
    else if steps.now () >= deadline then call_timeout steps
    else (
      Input.press steps.submit Wire.B;
      go ())
  in
  go ()

(* A battle screen with no command menu, as a double battle's target choice
   left open by keys pressed while the battle began, reads as neither battle
   nor overworld: B backs out to the command menu, up to [backout_limit] times
   [backout_watch_ms] apart, before the walk gives up. *)
let backout_limit = 3
let backout_watch_ms = 2_000

let rec resolve_non_overworld steps ~expect_talk ~deadline ~backouts =
  let s = steps.read_screen () in
  if s.overworld then Ok Map_walk.Continue
  else if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if Option.is_some (steps.read_battle_slot ()) then battle steps
  else if steps.now () >= deadline && expect_talk then Ok Map_walk.Talk_started
  else if steps.now () >= deadline && s.dialog then clear_call steps
  else if steps.now () >= deadline && backouts < backout_limit then (
    steps.log "no battle menu after the interrupt; B to back out to it.";
    Input.press steps.submit Wire.B;
    resolve_non_overworld steps ~expect_talk
      ~deadline:(steps.now () +. float_of_int backout_watch_ms)
      ~backouts:(backouts + 1))
  else if steps.now () >= deadline then
    Error (steps.failed "flee_failed" "no battle menu after ride interrupt.")
  else (
    Input.wait steps.submit step_wait_ms;
    resolve_non_overworld steps ~expect_talk ~deadline ~backouts)

let check_interrupt steps ~ride ~expect_talk () =
  let s = steps.read_screen () in
  if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if s.overworld && s.dialog then
    Result.map
      (fun () -> Map_walk.Battle_over)
      (After_wild_win.clear_dialog (after_steps steps))
  else if s.overworld then Ok Map_walk.Continue
  else
    let ms = if ride then ride_battle_detect_ms else walk_battle_detect_ms in
    resolve_non_overworld steps ~expect_talk
      ~deadline:(steps.now () +. float_of_int ms)
      ~backouts:0

(* A wild battle that starts after the last walk turns the end save's X into
   the battle's ball wheel: B closes it, then the battle is fought. *)
let clear_watch_ms = 2_000
let clear_poll_ms = 250

let clear steps =
  Input.press steps.submit Wire.B;
  let deadline = steps.now () +. float_of_int clear_watch_ms in
  let rec watch () =
    if Option.is_some (steps.read_battle_slot ()) then
      Result.map ignore
        (check_interrupt steps ~ride:false ~expect_talk:false ())
    else if steps.now () >= deadline then
      Error (steps.failed "no_wild_battle" "no wild battle's menu in 2 s.")
    else (
      Input.wait steps.submit clear_poll_ms;
      watch ())
  in
  watch ()

let end_battle steps =
  if (steps.read_screen ()).overworld then false
  else
    match check_interrupt steps ~ride:true ~expect_talk:false () with
    | Ok Map_walk.Battle_over -> true
    | _ -> false

let rec retry_over_battle steps ~battles f =
  match f () with
  | Ok () -> Ok ()
  | Error _ as err ->
      if battles > 0 && end_battle steps then
        retry_over_battle steps ~battles:(battles - 1) f
      else err

module Input = Sv_actions.Story_input

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let run_slot = 3
let flee_limit_ms = 30_000
let trapped_limit_ms = 90_000
let ms_per_s = 1000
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
let off_menu steps s ~move ~on_moves ~pressed_at =
  let unknown = steps.now () -. pressed_at >= float_of_int unknown_screen_ms in
  match move with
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
          (trapped_limit_ms / ms_per_s)))

let rec fight_trapped steps ~deadline =
  let s = steps.read_screen () in
  if s.overworld then (
    steps.log "trapped wild battle over; back in the overworld.";
    Ok ())
  else if steps.now () >= deadline then trapped_timeout steps
  else (
    trapped_step steps s;
    fight_trapped steps ~deadline)

let trapped steps =
  steps.log "Run did not work 3 times (trapped?); fighting on with Tackle.";
  fight_trapped steps ~deadline:(steps.now () +. float_of_int trapped_limit_ms)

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
    Ok ())
  else if steps.now () >= f.deadline then flee_timeout steps
  else
    match steps.read_battle_slot () with
    | Some slot -> flee_on_menu steps f slot
    | None -> flee_off_menu steps f s

and flee_off_menu steps f s =
  let move = steps.read_move_slot () in
  let pressed_at =
    off_menu steps s ~move ~on_moves:Wire.B ~pressed_at:f.pressed_at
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

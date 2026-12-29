module Input = Sv_actions.Story_input

type screen = { dialog : bool; overworld : bool; grey_box : bool }

let story_screen s : Story_walk.screen =
  { dialog = s.dialog; overworld = s.overworld }

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  read_next_pokemon_prompt : unit -> int option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let run_slot = 3

(* Room for a few Runs that fail and a lead that then faints: such a Run costs
   the turn, about 9 s with the wild's attack, and a faint about 15 s. *)
let flee_limit_ms = 60_000
let trapped_limit_ms = 90_000
let ms_per_s = 1000
let step_wait_ms = 400

(* The player stands from the overworld's return to the look that sees it. *)
let after_run_wait_ms = 100

(* B after this long on a screen no reader knows: it backs out of a move menu
   the reader misses and does nothing during a turn's animations. *)
let unknown_screen_ms = 5_000

let step_toward_run steps slot =
  if slot = run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

(* A flee whose Run brings the battle menu back [trapped_runs] times is
   taken for trapped, so it fights on with [trapped_move] (Tackle), in case the
   first move does not hurt this wild. *)
let trapped_runs = 3
let trapped_move = 2

let step_toward_move steps slot =
  if slot = trapped_move then Input.press steps.submit Wire.A
  else if slot < trapped_move then Input.press steps.submit Wire.Down
  else Input.press steps.submit Wire.Up

(* The prompt a wild battle shows when the lead faints: row 0 sends in the
   next Pokémon, row 1 runs. *)
let run_row = 1

type off_menu = Pressed_at of float | Lead_fainted of int

(* One step off the battle menu: [on_moves] on the move menu, B through
   dialog (A could answer yes to "learn a new move?") and unknown screens, but
   the faint prompt on a screen unknown for 5 s, which B does not leave. *)
let off_menu ?(wait_ms = step_wait_ms) steps s ~move ~on_moves ~pressed_at =
  let unknown = steps.now () -. pressed_at >= float_of_int unknown_screen_ms in
  match move with
  | Some _ -> Pressed_at (Input.press steps.submit on_moves |> steps.now)
  | None when s.dialog ->
      Pressed_at (Input.press steps.submit Wire.B |> steps.now)
  | None when unknown -> (
      match steps.read_next_pokemon_prompt () with
      | Some row -> Lead_fainted row
      | None -> Pressed_at (Input.press steps.submit Wire.B |> steps.now))
  | None ->
      Input.wait steps.submit wait_ms;
      Pressed_at pressed_at

(* Run on the faint prompt: Down to it, a look that the cursor is there, A. *)
let answer_prompt steps row =
  steps.log "the lead fainted; choosing Run on the next-Pokémon prompt.";
  if row <> run_row then (
    Input.press steps.submit Wire.Down;
    Input.wait steps.submit step_wait_ms);
  let on_run =
    row = run_row || steps.read_next_pokemon_prompt () = Some run_row
  in
  if on_run then Input.press steps.submit Wire.A;
  steps.now ()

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

(* A wild battle shows no person's grey box (its lines sit on a dark band):
   off the overworld it is the blackout's line (hurrying to a Pokémon Center)
   on a black screen, then the nurse's at the counter. *)
let blacked_out s = s.grey_box && not s.overworld

let blackout steps =
  Error
    (steps.failed "blacked_out"
       "the party blacked out in a wild battle (a person's grey box off the \
        overworld: the line about hurrying to a Pokémon Center); the player is \
        at a Pokémon Center, off the route.")

type fled = Fled | Fled_fainted

let flee_timeout steps =
  let limit_s = flee_limit_ms / ms_per_s in
  Printf.sprintf "could not flee wild battle back to the overworld within %d s."
    limit_s
  |> steps.failed "flee_failed" |> Result.error

let trapped_timeout steps =
  Error
    (steps.failed "trapped_fight_failed"
       (Printf.sprintf "a trapped wild battle did not end within %d s."
          (trapped_limit_ms / ms_per_s)))

let rec fight_trapped steps ~deadline =
  let s = steps.read_screen () in
  if blacked_out s then blackout steps
  else if s.overworld then (
    steps.log "trapped wild battle over; back in the overworld.";
    Ok ())
  else if steps.now () >= deadline then trapped_timeout steps
  else (
    trapped_step steps s;
    fight_trapped steps ~deadline)

let trapped steps =
  steps.log "Run did not work 3 times (trapped?); fighting on with Tackle.";
  fight_trapped steps ~deadline:(steps.now () +. float_of_int trapped_limit_ms)

(* [fainted]: Run was chosen on the faint prompt; [runs]: times the battle
   menu came back after a Run; [ran]: Run was pressed and the menu has not
   come back yet; [left]: the menu has gone since that Run, so a menu still on
   screen right after the press is not a return; [pressed_at]: when a button
   was last pressed. *)
type flee = {
  fainted : bool;
  runs : int;
  ran : bool;
  left : bool;
  deadline : float;
  pressed_at : float;
}

let returned f = f.ran && f.left

let rec flee_until_overworld steps f =
  let s = steps.read_screen () in
  if blacked_out s then blackout steps
  else if s.overworld then (
    steps.log "fled wild battle; back in the overworld.";
    Ok (if f.fainted then Fled_fainted else Fled))
  else if steps.now () >= f.deadline then flee_timeout steps
  else
    match steps.read_battle_slot () with
    | Some slot -> flee_on_menu steps f slot
    | None -> flee_off_menu steps f s

and flee_off_menu steps f s =
  let move = steps.read_move_slot () in
  let wait_ms = if f.ran then after_run_wait_ms else step_wait_ms in
  let pressed_at, fainted =
    match
      off_menu ~wait_ms steps s ~move ~on_moves:Wire.B ~pressed_at:f.pressed_at
    with
    | Pressed_at t -> (t, f.fainted)
    | Lead_fainted row -> (answer_prompt steps row, true)
  in
  flee_until_overworld steps { f with left = f.ran; pressed_at; fainted }

and flee_on_menu steps f slot =
  let runs = if returned f then f.runs + 1 else f.runs in
  if runs >= trapped_runs then
    Result.map
      (fun () -> if f.fainted then Fled_fainted else Fled)
      (trapped steps)
  else (
    step_toward_run steps slot;
    let ran = slot = run_slot || (f.ran && not f.left) in
    flee_until_overworld steps
      { f with runs; ran; left = false; pressed_at = steps.now () })

let start steps ~fainted ~pressed_at =
  flee_until_overworld steps
    {
      fainted;
      runs = 0;
      ran = false;
      left = false;
      deadline = steps.now () +. float_of_int flee_limit_ms;
      pressed_at;
    }

let flee steps = start steps ~fainted:false ~pressed_at:(steps.now ())

let flee_fainted steps row =
  let pressed_at = answer_prompt steps row in
  start steps ~fainted:true ~pressed_at

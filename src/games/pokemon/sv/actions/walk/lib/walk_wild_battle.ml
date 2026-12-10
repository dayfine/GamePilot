module Input = Sv_actions.Story_input

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  read_grey_box : unit -> bool;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  read_next_pokemon_prompt : unit -> int option;
  level_up : Pokemon_battle.Level_up.game_steps;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let fight_slot = 0
let run_slot = Wild_flee.run_slot
let walk_battle_detect_ms = 12_000
let ride_battle_detect_ms = 20_000

(* Long enough for 3 slow turns: the turn count is the real bound. *)
let fight_limit_ms = 90_000
let ms_per_s = 1000
let fight_turn_limit = 3
let step_wait_ms = Wild_flee.step_wait_ms
let ( let* ) = Result.bind

let flee_steps steps : Wild_flee.game_steps =
  {
    read_screen = steps.read_screen;
    read_battle_slot = steps.read_battle_slot;
    read_move_slot = steps.read_move_slot;
    read_next_pokemon_prompt = steps.read_next_pokemon_prompt;
    submit = steps.submit;
    now = steps.now;
    failed = steps.failed;
    log = steps.log;
  }

let flee steps =
  Result.map
    (fun () -> Map_walk.Battle_over)
    (Wild_flee.flee (flee_steps steps))

let step_toward_fight steps slot =
  if slot = fight_slot then Input.press steps.submit Wire.A
  else if slot = run_slot then Input.press steps.submit Wire.Down
  else Input.press steps.submit Wire.Up

(* [moves]: the move menu's slots refused this turn ({!Move_menu_watch});
   [expect_talk]: the walk waits for a talk ({!After_wild_win.clear});
   [chose]: A went to a move on the menu the reader saw, since the battle menu
   last showed; [taken]: that menu has gone since, so the move was taken and
   the battle menu's return is a new turn. A press the game refuses leaves
   the menu up, and B out of a move menu the reader misses chose nothing:
   neither is a turn. GamePilot's own: the fork's walk battles count no
   turns. *)
type fight = {
  expect_talk : bool;
  turns : int;
  chose : bool;
  taken : bool;
  deadline : float;
  pressed_at : float;
  moves : Move_menu_watch.t;
}

let give_up steps reason =
  steps.log (reason ^ "; fleeing.");
  flee steps

(* The lead fainted: Run on the prompt, as a player would, rather than send in
   the next Pokémon to a wild that just won. GamePilot's own: the fork's walk
   battles (run_battle_press_A) stop when the lead faints; its SinglesBattler
   sends the next one in. *)
let lead_fainted steps row =
  steps.log "the lead fainted; fleeing.";
  Result.map
    (fun () -> Map_walk.Battle_over)
    (Wild_flee.flee_fainted (flee_steps steps) row)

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
    (After_wild_win.clear (after_steps steps) ~expect_talk:f.expect_talk)

(* Logs the slot this look found refused, if any. *)
let log_refusal steps ~before moves =
  let earlier = List.length (Move_menu_watch.refused before) in
  match Move_menu_watch.refused moves with
  | slot :: rest when List.length rest = earlier ->
      steps.log (Printf.sprintf "move slot %d refused (no PP left?)." slot)
  | _ -> ()

(* The battle menu: a new turn when it is back after a move was taken (or
   first shows). *)
let rec fight_on_menu steps f slot =
  let turns = if f.taken then f.turns + 1 else f.turns in
  if turns > fight_turn_limit then
    give_up steps
      (Printf.sprintf "wild battle not won in %d turns" fight_turn_limit)
  else (
    step_toward_fight steps slot;
    fight_until_overworld steps
      {
        f with
        turns;
        chose = false;
        taken = false;
        pressed_at = steps.now ();
        moves = Move_menu_watch.restart f.moves;
      })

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
    | None -> fight_off_menu steps f s

(* On the move menu: Up or Down to the walk's first move, A on the cursor's
   move, Down past a refused one, a flee once all 4 are refused. GamePilot's
   own: the fork's walk battles press Down after 3 tries of a move and never
   flee ({!Move_menu_watch}). *)
and fight_on_moves steps f step =
  match step with
  | Move_menu_watch.All_refused ->
      give_up steps "every move was refused (no PP left?)"
  | Next_slot | Down_to_first ->
      Input.press steps.submit Wire.Down;
      fight_until_overworld steps
        { f with chose = false; pressed_at = steps.now () }
  | Up_to_first ->
      Input.press steps.submit Wire.Up;
      fight_until_overworld steps
        { f with chose = false; pressed_at = steps.now () }
  | Press_a ->
      Input.press steps.submit Wire.A;
      fight_until_overworld steps
        { f with chose = true; pressed_at = steps.now () }

(* Off the battle menu: one read of the move menu, the refusals counted,
   then one step. *)
and fight_off_menu steps f s =
  let move = steps.read_move_slot () in
  let step, moves = Move_menu_watch.step f.moves ~now:(steps.now ()) ~move in
  log_refusal steps ~before:f.moves moves;
  let taken = f.taken || (f.chose && Option.is_none move) in
  let f = { f with taken; moves } in
  match step with
  | Some step -> fight_on_moves steps f step
  | None -> (
      match
        Wild_flee.off_menu (flee_steps steps) s ~move ~on_moves:Wire.A
          ~pressed_at:f.pressed_at
      with
      | Pressed_at pressed_at ->
          fight_until_overworld steps { f with pressed_at }
      | Lead_fainted row -> lead_fainted steps row)

let fight steps ~wild_move ~expect_talk =
  fight_until_overworld steps
    {
      expect_talk;
      turns = 0;
      chose = false;
      taken = true;
      deadline = steps.now () +. float_of_int fight_limit_ms;
      pressed_at = steps.now ();
      moves = Move_menu_watch.start ~first:wild_move;
    }

let battle steps ~wild_move ~expect_talk =
  steps.log "wild battle interrupted the walk; fighting.";
  fight steps ~wild_move ~expect_talk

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

(* Off the overworld, the talk a walk waits for is a person's grey box: a
   wild battle's opening fades to black, which reads as the teal box printing.
   Any other box still ends the wait for a talk at the deadline. GamePilot's
   own: the fork's walks wait for a dialog box of either colour. *)
let talk_off_overworld steps (s : screen) = s.dialog && steps.read_grey_box ()

(* An evolution after a win that the 2 s watch let go starts as the walk goes
   on, and its scene is no overworld: B (a call's, or the fight's on a screen
   no reader knows) would cancel it, so the shared Level_up answers it first. *)
let at_deadline steps ~wild_move ~expect_talk (s : screen) =
  let* answered = After_wild_win.answer_shown (after_steps steps) in
  if answered then Ok Map_walk.Battle_over
  else if s.dialog then clear_call steps
  else battle steps ~wild_move ~expect_talk

(* No battle menu by the deadline (a target choice left open as the battle
   began): the fight's B on a screen no reader knows backs out to it. *)
let rec resolve_non_overworld steps ~wild_move ~expect_talk ~deadline =
  let s = steps.read_screen () in
  if s.overworld then Ok Map_walk.Continue
  else if expect_talk && talk_off_overworld steps s then
    Ok Map_walk.Talk_started
  else if Option.is_some (steps.read_battle_slot ()) then
    battle steps ~wild_move ~expect_talk
  else if steps.now () >= deadline && expect_talk then Ok Map_walk.Talk_started
  else if steps.now () >= deadline then
    at_deadline steps ~wild_move ~expect_talk s
  else (
    Input.wait steps.submit step_wait_ms;
    resolve_non_overworld steps ~wild_move ~expect_talk ~deadline)

let check_interrupt steps ~wild_move ~ride ~expect_talk () =
  let s = steps.read_screen () in
  if expect_talk && s.dialog && s.overworld then
    Ok
      (Talk_confirm.held
         {
           read_dialog = (fun () -> (steps.read_screen ()).dialog);
           submit = steps.submit;
           log = steps.log;
         })
  else if expect_talk && talk_off_overworld steps s then
    Ok Map_walk.Talk_started
  else if s.overworld && s.dialog then
    Result.map
      (fun () -> Map_walk.Battle_over)
      (After_wild_win.clear_dialog (after_steps steps))
  else if s.overworld then Ok Map_walk.Continue
  else
    let ms = if ride then ride_battle_detect_ms else walk_battle_detect_ms in
    resolve_non_overworld steps ~wild_move ~expect_talk
      ~deadline:(steps.now () +. float_of_int ms)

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
        (check_interrupt steps ~wild_move:None ~ride:false ~expect_talk:false ())
    else if steps.now () >= deadline then
      Error (steps.failed "no_wild_battle" "no wild battle's menu in 2 s.")
    else (
      Input.wait steps.submit clear_poll_ms;
      watch ())
  in
  watch ()

let end_battle steps ~wild_move =
  if (steps.read_screen ()).overworld then false
  else
    match check_interrupt steps ~wild_move ~ride:true ~expect_talk:false () with
    | Ok Map_walk.Battle_over -> true
    | _ -> false

let rec retry_over_battle steps ~wild_move ~battles f =
  match f () with
  | Ok () -> Ok ()
  | Error _ as err ->
      if battles > 0 && end_battle steps ~wild_move then
        retry_over_battle steps ~wild_move ~battles:(battles - 1) f
      else err

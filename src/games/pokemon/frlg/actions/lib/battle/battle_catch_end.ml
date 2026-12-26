module CR = Pokemon_catch.Catch_runner
module Dialog = Frlg_readers.Dialog
module Battle_yes_no = Frlg_readers.Battle_yes_no
module WG = Screen_graph.Watch_graph
module SW = Screen_graph.Screen_watch

type timing = {
  poll_ms : int;
  presses_per_check : int;
  black_timeout_ms : float;
  timeout_ms : float;
}

let default_timing =
  {
    poll_ms = 500;
    presses_per_check = 4;
    black_timeout_ms = 10_000.;
    timeout_ms = 60_000.;
  }

let caught_hold_ms = 300.

(* While the question has yet to hold: looks this far apart, no B. *)
let hold_poll_ms = 50

type sight = Nickname_question | Other_yes_no | Black | Other

type game_steps = {
  look : unit -> sight;
  now : unit -> float;
  wait : int -> unit;
  press_b : unit -> unit;
  overworld_shows : unit -> bool;
}

let probes =
  Dialog.probes @ Dialog.yes_no_probes @ Battle_yes_no.probes
  @ Frlg_readers.Battle_screen.probes @ Frlg_readers.Screen_facts.probes
  @ Frlg_readers.Start_menu.probes

(* The battle's own box on the Switch, the overworld's arrow (mGBA). Which HP
   boxes are up tells the battle's questions apart: a move to learn has only
   the player's (the foe fainted), "Use next POKéMON?" only the foe's (the
   player's battler fainted, B answers No and flees), and the nickname question
   both, the caught Pokémon back on screen with its box. *)
let other_yes_no m =
  let foe = Frlg_readers.Battle_screen.foe_box m in
  (Battle_yes_no.move_learn m && not foe)
  || (foe && not (Frlg_readers.Battle_screen.player_box_left m))

(* A catch always asks the nickname question first (pokefirered
   battle_script_1.s, [BattleScript_SuccessBallThrow]); a fainted foe or a
   blackout reaches the overworld without it, so the overworld is no catch. *)
let nickname_question m =
  Option.is_some (Dialog.yes_no_arrow m)
  || (Battle_yes_no.yes_no_box m && not (other_yes_no m))

let black m =
  (Frlg_readers.Screen_facts.of_measurements m).fade = Screen_state.Fade.Black

let sight_of = function
  | Some m when nickname_question m -> Nickname_question
  | Some m when Battle_yes_no.yes_no_box m -> Other_yes_no
  | Some m when black m -> Black
  | Some _ | None -> Other

let live_game_steps () =
  {
    look = (fun () -> sight_of (Effects.read ()));
    now = Effects.now;
    wait = Switch.Switch_presses.wait;
    press_b = (fun () -> Menu_input.press ~cooldown_ms:0 Wire.B);
    overworld_shows = Pacing_steps.overworld_shows;
  }

let caught_outcome ~balls_thrown : string option * CR.event =
  if balls_thrown > 0 then
    (Some "FRLG catch: the nickname question: caught", CR.Caught)
  else (None, CR.Unexpected "nickname question before any ball was thrown")

let foe_fainted ~log : CR.event =
  log "FRLG catch: the overworld with no nickname question: the foe fainted";
  CR.Foe_fainted

(* The Safari Zone deals no damage: back in the overworld, the foe fled. *)
let foe_fled ~log : CR.event =
  log "FRLG Safari: the overworld with no nickname question: the foe fled";
  CR.Foe_ended

let no_catch ~log ~fled = if fled then foe_fled ~log else foe_fainted ~log
let stuck_black = CR.Unexpected "the battle's black screen did not clear"

let other_question =
  CR.Unexpected "a YES/NO that is not the nickname question: nothing pressed"

let timed_out =
  CR.Unexpected "timed out before the battle's end (no nickname question)"

type state = Watching

(* After the overworld check (START, about 1.4 s on the Switch), a fresh look
   before B: the question may have come up meanwhile, and B would answer it. *)
let advance_other ~log ~fled t steps ~poll =
  if poll mod t.presses_per_check <> 0 then WG.Continue
  else if steps.overworld_shows () then WG.Stop (no_catch ~log ~fled)
  else
    match steps.look () with
    | Other ->
        steps.press_b ();
        WG.Continue
    | Other_yes_no -> WG.Stop other_question
    | Nickname_question | Black -> WG.Immediate_recheck

let watching_node ~log ~fled t steps ~balls_thrown =
  let caught_log, caught_event = caught_outcome ~balls_thrown in
  let caught_hold =
    WG.Hold_ms { duration_ms = caught_hold_ms; poll_ms = hold_poll_ms }
  in
  let black_hold =
    WG.Hold_ms { duration_ms = t.black_timeout_ms; poll_ms = t.poll_ms }
  in
  let edges =
    [
      WG.edge ?log:caught_log ~hold:caught_hold (( = ) Nickname_question)
        (WG.Finish caught_event);
      WG.edge (( = ) Other_yes_no) (WG.Finish other_question);
      WG.edge ~hold:black_hold (( = ) Black) (WG.Finish stuck_black);
    ]
  in
  {
    WG.edges;
    advance = WG.Step (advance_other ~log ~fled t steps);
    poll_ms = t.poll_ms;
  }

let watch_graph ~log ~fled t steps ~balls_thrown : (state, sight, CR.event) WG.t
    =
  let node_val = watching_node ~log ~fled t steps ~balls_thrown in
  {
    name = "frlg_catch_end";
    probes;
    classify = (fun m -> sight_of (Some m));
    initial = Watching;
    states = [ Watching ];
    node = (fun Watching -> node_val);
    timeout_ms = t.timeout_ms;
    on_timeout = (fun Watching -> timed_out);
    show = (fun Watching -> "Watching");
  }

let watch_steps ~log steps : sight SW.game_steps =
  {
    read_sight = (fun ~timeout_ms:_ -> Some (steps.look (), steps.now ()));
    now = steps.now;
    wait = steps.wait;
    send = (fun _ -> ());
    log;
  }

let finish ~log ?(fled = false) t steps ~balls_thrown =
  SW.run (watch_graph ~log ~fled t steps ~balls_thrown) (watch_steps ~log steps)

let on_console ~log ?fled ~balls_thrown () =
  Effects.with_probes probes (fun () ->
      finish ~log ?fled default_timing (live_game_steps ()) ~balls_thrown)

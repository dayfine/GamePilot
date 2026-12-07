module CR = Pokemon_catch.Catch_runner
module Dialog = Frlg_readers.Dialog
module Battle_yes_no = Frlg_readers.Battle_yes_no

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

(* The battle's own box on the Switch, the overworld's arrow (mGBA). With an
   HP box up it is another question: a move to learn (the player's box) or
   "Use next POKéMON?" (the foe's), where B answers No and flees. *)
let other_yes_no m =
  Battle_yes_no.move_learn m || Frlg_readers.Battle_screen.foe_box m

(* A catch always asks the nickname question first (pokefirered
   battle_script_1.s, [BattleScript_SuccessBallThrow]); a fainted foe or a
   blackout reaches the overworld without it, so the overworld is no catch. *)
let question m =
  Option.is_some (Dialog.yes_no_arrow m)
  || (Battle_yes_no.yes_no_box m && not (other_yes_no m))

let black m =
  (Frlg_readers.Screen_facts.of_measurements m).fade = Screen_state.Fade.Black

let sight_of = function
  | Some m when question m -> Nickname_question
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

(* Since when the question, and the black screen, have read. *)
type seen = { question_since : float option; black_since : float option }

let nothing_seen = { question_since = None; black_since = None }

let caught ~log ~balls_thrown : CR.event =
  if balls_thrown > 0 then (
    log "FRLG catch: the nickname question: caught";
    CR.Caught)
  else CR.Unexpected "nickname question before any ball was thrown"

let foe_fainted ~log : CR.event =
  log "FRLG catch: the overworld with no nickname question: the foe fainted";
  CR.Foe_fainted

let stuck_black = CR.Unexpected "the battle's black screen did not clear"

let other_question =
  CR.Unexpected "a YES/NO that is not the nickname question: nothing pressed"

let timed_out =
  CR.Unexpected "timed out before the battle's end (no nickname question)"

(* The question read: since when, and whether it has held; no B until it has
   (the fork takes one frame). *)
let on_question ~log ~balls_thrown ~now seen ~again =
  match seen.question_since with
  | Some since when now -. since >= caught_hold_ms -> caught ~log ~balls_thrown
  | Some _ -> again seen hold_poll_ms
  | None -> again { question_since = Some now; black_since = None } hold_poll_ms

(* A black screen that holds pauses the step, where the fork presses on. *)
let on_black t ~now seen ~again =
  match seen.black_since with
  | Some since when now -. since >= t.black_timeout_ms -> stuck_black
  | Some _ -> again seen t.poll_ms
  | None -> again { question_since = None; black_since = Some now } t.poll_ms

(* After the overworld check (START, about 1.4 s on the Switch), a fresh look
   before B: the question may have come up meanwhile, and B would answer it. *)
let press_unless_changed t steps ~again =
  match steps.look () with
  | Other ->
      steps.press_b ();
      again nothing_seen t.poll_ms
  | Other_yes_no -> other_question
  | Nickname_question | Black -> again nothing_seen 0

let rec look ~log t steps ~balls_thrown ~deadline seen polls =
  let now = steps.now () in
  (* The next look [ms] after this one: a B press or an overworld check in
     between counts toward it, as the fork's looks are 500 ms apart. *)
  let again ?(polls = polls) seen ms =
    steps.wait (max 0 (ms - int_of_float (steps.now () -. now)));
    look ~log t steps ~balls_thrown ~deadline seen polls
  in
  match steps.look () with
  | _ when now >= deadline -> timed_out
  | Nickname_question ->
      on_question ~log ~balls_thrown ~now seen ~again:(fun s ms -> again s ms)
  | Black -> on_black t ~now seen ~again:(fun s ms -> again s ms)
  | Other_yes_no -> other_question
  | Other when polls mod t.presses_per_check <> 0 ->
      again ~polls:(polls + 1) nothing_seen t.poll_ms
  | Other when steps.overworld_shows () -> foe_fainted ~log
  | Other -> press_unless_changed t steps ~again:(again ~polls:(polls + 1))

let finish ~log t steps ~balls_thrown =
  look ~log t steps ~balls_thrown
    ~deadline:(steps.now () +. t.timeout_ms)
    nothing_seen 1

let on_console ~log ~balls_thrown =
  Effects.with_probes probes (fun () ->
      finish ~log default_timing (live_game_steps ()) ~balls_thrown)

(** How a FireRed wild battle ended after a ball: a catch only when the caught
    Pokémon's nickname question ("Give a nickname to the caught ...?", its
    Yes/No, {!sight}) holds for {!caught_hold_ms}; the foe fainting when the
    battle ends without it; and a pause when a black screen does not clear.

    Ported from the fork's wait for the throw
    (Programs/AutoStory/PokemonFRLG_AutoStoryCaptureConsole.cpp): the nickname
    question is the catch, and every fourth look with nothing read checks the
    overworld (START opens the Start menu only there), else presses B through
    the messages, 500 ms between looks, for 60 s. The verdicts follow
    GamePilot's BDSP fix (bdsp/actions/lib/battle_catch_end.ml, PR 512).

    Where we deliberately differ from the fork: the fork counts the overworld
    after the throw as a catch; here it is
    {!Pokemon_catch.Catch_runner.Foe_fainted}, since a catch always asks the
    nickname question first (pokefirered battle_script_1.s,
    [BattleScript_SuccessBallThrow]) and a foe that faints (poison, recoil,
    Destiny Bond) or a party that blacks out does not; the question must read
    for {!caught_hold_ms}, with no B pressed until it has (the fork takes one
    frame); and a black screen that holds [timing.black_timeout_ms] stops the
    step with no verdict ({!Pokemon_catch.Catch_runner.Unexpected}, a pause),
    where the fork presses on. After an overworld check that fails, the frame is
    read again before B (the fork presses at once): the check takes about 1.4 s
    on the Switch, and the question that came up during it was answered No by
    that B (console B, 2026-11-30). A Pokédex page for a new species comes
    before the question: B moves it on, as the fork's. *)

type timing = {
  poll_ms : int;
      (** From one look to the next, a B press or an overworld check in between
          included: 500 ms, the fork's. *)
  presses_per_check : int;
      (** Looks between overworld checks and B presses: 4, the fork's. *)
  black_timeout_ms : float;
      (** How long a black screen may hold before the step pauses: 10 s. *)
  timeout_ms : float;  (** The most the step takes: 60 s, the fork's. *)
}
(** The step's waits. *)

val default_timing : timing
(** The timings above. *)

val caught_hold_ms : float
(** How long the nickname question must read before the battle counts as a
    catch: 300 ms, as BDSP's received screen. *)

(** What the latest frame shows. *)
type sight =
  | Nickname_question
      (** After a ball, "Give a nickname to the caught ...?": the Yes/No arrow
          over a text box ({!Frlg_readers.Dialog.yes_no_arrow}), or the battle's
          YES/NO box ({!Frlg_readers.Battle_yes_no.yes_no_box}, where the Switch
          shows the question) with both HP boxes gone. *)
  | Other_yes_no
      (** The battle's YES/NO with an HP box up: a move to learn or "Use next
          POKéMON?". B would answer No (and flee), so the step stops there
          ({!Pokemon_catch.Catch_runner.Unexpected}) with nothing pressed. *)
  | Black  (** A black fade ({!Frlg_readers.Screen_facts}). *)
  | Other  (** Anything else: the battle's messages, a Pokédex page. *)

type game_steps = {
  look : unit -> sight;  (** The latest frame, read. *)
  now : unit -> float;  (** The time, in ms. *)
  wait : int -> unit;  (** Wait this many ms. *)
  press_b : unit -> unit;  (** B, moving a message on. *)
  overworld_shows : unit -> bool;
      (** The overworld, checked with START (as the fork does): the battle is
          over. *)
}
(** What the step reads and does in the game. *)

val probes : Wire.probe_spec list
(** The readers {!live_game_steps} read: the dialog and its Yes/No arrow, the
    battle's YES/NO box and HP boxes, the screen's fade and the Start menu. *)

val live_game_steps : unit -> game_steps
(** The steps on the console ({!Pacing_steps.overworld_shows} for the
    overworld). The caller has {!probes} subscribed. *)

val finish :
  log:(string -> unit) ->
  timing ->
  game_steps ->
  balls_thrown:int ->
  Pokemon_catch.Catch_runner.event
(** After a ball, once the battle shows its end (the battle's [Battle_over] or
    its Yes/No): {!Pokemon_catch.Catch_runner.Caught} when the nickname question
    held and a ball was thrown, {!Pokemon_catch.Catch_runner.Foe_fainted} when
    the overworld came back without it, and
    {!Pokemon_catch.Catch_runner.Unexpected} for the question with no ball, a
    black screen that did not clear, or nothing within [timing.timeout_ms]. The
    question is left unanswered for the caller. Never [Caught] on a black screen
    or the overworld. *)

val on_console :
  log:(string -> unit) -> balls_thrown:int -> Pokemon_catch.Catch_runner.event
(** {!finish} with {!default_timing} and {!live_game_steps}, {!probes}
    subscribed for it. *)

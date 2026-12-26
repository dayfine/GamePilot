(** How a FireRed wild battle ended after a ball: a catch only when the nickname
    question ({!sight}) holds for {!caught_hold_ms}; the foe fainting when the
    overworld comes back without it; a pause when a black screen does not clear.

    Ported from the fork's wait for the throw
    (Programs/AutoStory/PokemonFRLG_AutoStoryCaptureConsole.cpp). Unlike the
    fork, the overworld is no catch and a black screen that holds pauses. *)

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

val nickname_question : Effects.measurements -> bool
(** {!Nickname_question} in one frame. A species already in the Pokédex is asked
    about with both HP boxes still up. *)

(** What the latest frame shows. *)
type sight =
  | Nickname_question
      (** After a ball, "Give a nickname to the caught ...?": the Yes/No arrow
          over a text box ({!Frlg_readers.Dialog.yes_no_arrow}), or the battle's
          YES/NO box ({!Frlg_readers.Battle_yes_no.yes_no_box}) with both HP
          boxes up (the caught Pokémon back on screen) or both gone. *)
  | Other_yes_no
      (** The battle's YES/NO with one HP box up: a move to learn (the player's)
          or "Use next POKéMON?" (the foe's). B would answer No (and flee), so
          the step stops there ({!Pokemon_catch.Catch_runner.Unexpected}) with
          nothing pressed. *)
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
  ?fled:bool ->
  timing ->
  game_steps ->
  balls_thrown:int ->
  Pokemon_catch.Catch_runner.event
(** After a ball: [Caught] when the nickname question held, [Foe_fainted] when
    the overworld came back without it ([Foe_ended] when [fled], the Safari
    Zone), else [Unexpected] (no ball, a black screen held, or a timeout). The
    question is left unanswered for the caller. *)

val on_console :
  log:(string -> unit) ->
  ?fled:bool ->
  balls_thrown:int ->
  unit ->
  Pokemon_catch.Catch_runner.event
(** {!finish} with {!default_timing} and {!live_game_steps}, {!probes}
    subscribed for it. *)

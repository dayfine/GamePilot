(** Waiting until FireRed's overworld is at rest: nothing showing (no box, fade
    or battle, {!Frlg_readers.Screen_facts}) for a while, with no press sent, as
    the fork waits for it
    (Programs/AutoStory/PokemonFRLG_AutoStoryQuietOverworld.h and
    PokemonFRLG_AutoStoryStepInterrupts.cpp, described as
    Pokemon/AutoStory/Pokemon_StoryInterrupts.cpp does). A tap sent in the half
    second after a battle's black ends is lost. Unlike the fork's 400 ms looks,
    every frame is watched, so the wait ends up to a look sooner. *)

type showing = {
  fade : Screen_state.Fade.t;
  dialog : bool;  (** a text box, with or without a Yes/No box *)
  battle : bool;
}
(** What one frame shows. *)

val nothing : showing
(** No fade, no box, no battle. *)

type settle = {
  seen : bool;  (** a frame came during the wait *)
  showing : showing;  (** what the last frame showed *)
  quiet_ms : float;  (** how long it had shown that unchanged *)
}
(** How the screen ended a wait. *)

type watch
(** A wait's frames so far. *)

val start : t_ms:float -> watch
(** A fresh watch at [t_ms], nothing showing yet. *)

val see : watch -> t_ms:float -> showing -> watch
(** The watch after a frame at [t_ms]: the quiet starts over when what shows
    changed. *)

val judge : watch -> settle
(** The last frame's showing and its quiet. *)

val quiet : settle -> quiet_ms:int -> bool
(** A frame seen, nothing showing, for at least [quiet_ms]. *)

val describe : settle -> string
(** ["nothing showing (quiet 1.0 s)"], ["dialog box showing (quiet 0.3 s)"],
    ["no frame seen"]. *)

val after_battle_quiet_ms : int
(** 1000: the quiet that ends a wait after a battle or a box
    (Overworld/PokemonFRLG_MovementStepPresses.h), twice the half second a tap
    is lost in after a battle. *)

val battle_exit_timeout_ms : int
(** 10000: the longest wait for that quiet
    (Programs/AutoStory/PokemonFRLG_AutoStoryTrainerMessage.h). *)

val wait : quiet_ms:int -> timeout_ms:int -> settle
(** Watches every frame, {!Frlg_readers.Screen_facts.probes} subscribed, until
    the overworld is {!quiet} for [quiet_ms] or [timeout_ms] has passed; how the
    last frame ended. Presses nothing. *)

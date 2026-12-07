(** A on an A prompt until the game takes it, as PokemonLZA_AutoStoryWalks.cpp
    presses it, both for a walk into a talk and through a prompt (a door's "A
    Enter"). A walk into a talk is taken once a scene is under way on two reads
    in a row; a prompt that goes with no scene started nothing, and the walk
    goes on. A prompt is taken through on one read of a fade or a text or choice
    box. Three As at most each. *)

type game_steps = {
  submit : Wire.command -> unit;
  read_screen : unit -> Walk_screen.t;
  log : string -> unit;
  log_detail : string -> unit;
}
(** What the talk reads and does in the game (the walk's own steps). *)

(** Outcome of pressing A on an A prompt during a walk into a talk. *)
type talk_result =
  | Started  (** A scene is under way on two reads in a row. *)
  | Prompt_stayed of Engine_run.Failure.cause
      (** The prompt stayed up after three As with nothing open. *)
  | Nothing_started  (** The prompt went with nothing started. *)

val talk : game_steps -> string -> held_ms:int -> talk_result
(** [talk steps walk ~held_ms]: presses A on the prompt until a talk starts, the
    prompt stays up after three As, or the prompt goes with nothing started.
    [held_ms] (of the last leg) is for the log. *)

val press_through : game_steps -> unit
(** Through a prompt, as PokemonLZA_AutoStoryWalks.cpp: A on the prompt until
    the game takes it; a prompt still up after three As is logged, not failed
    (the scene after it fails instead). *)

val steady : game_steps -> bool
(** The prompt still up 300 ms on: a first glimpse can be it fading in or the
    player still moving. *)

val missing : game_steps -> bool
(** Free control with no A prompt and no text box, on two reads 300 ms apart
    (the {!steady} gap): nothing for A to take. *)

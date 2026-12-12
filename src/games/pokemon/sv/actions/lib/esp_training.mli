(** ESP training: Dendra's minigame, the Alfornada Gym test, ported from
    [run_esp_training] in
    [VideoGames/PokemonSV/Programs/Farming/PokemonSV_ESPTraining.cpp] in the
    fork, which AutoStory calls once per gym trainer
    ([PokemonSV_AutoStory_Segment_32.cpp], checkpoint 84).

    Each round, as the fork: wait up to 15 s for Dendra's speech bubble (none:
    the minigame is over, the run ends); wait up to 5 s for the emotion in it;
    answer it (red X, yellow A, blue B, green Y; grey, the round changing, B);
    wait up to 1 s for the answer to show pressed and press again if it does
    not; then wait up to 15 s for the bubble to vanish before the next emotion.
    No emotion read in 5 s ends the run after that round's press, as the fork's
    loop does (its default answer X pressed once more). Presses are held 80 ms
    with 400 ms after, the fork's timings.

    The fork's run never fails: what follows it (a trainer battle) shows whether
    it won. This returns [Ok] the same way, after logging what it answered. *)

type game_steps = {
  await_bubble : timeout_ms:int -> bool;
      (** Whether Dendra's speech bubble shows within [timeout_ms]
          ({!Sv_readers.Esp_training_screen.bubble_shown}). *)
  await_emotion :
    timeout_ms:int -> Sv_readers.Esp_training_screen.emotion option;
      (** The first emotion read within [timeout_ms]; [None] when none is. *)
  await_answer_pressed : timeout_ms:int -> bool;
      (** Whether the answer shows pressed within [timeout_ms]. *)
  await_bubble_gone : timeout_ms:int -> bool;
      (** Whether the bubble vanishes within [timeout_ms]. *)
  press : Wire.button -> unit;  (** One press, 80 ms held and 400 ms after. *)
  log : string -> unit;
}
(** What ESP training reads and does in the game. *)

type tally = { answered : int; round_changes : int }
(** Emotions answered (red, yellow, blue, green) and grey round changes. *)

val run : game_steps -> tally
(** Plays rounds until no bubble shows in 15 s or no emotion in 5 s. *)

val answer : Sv_readers.Esp_training_screen.emotion -> Wire.button
(** The button an emotion is answered with. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** {!Sv_readers.Esp_training_screen.probes}. *)

val live_game_steps :
  submit:Story_input.submit -> log:(string -> unit) -> game_steps
(** The Switch's steps over a checkpoint's [submit], under {!probes}: each wait
    an [Effects.await] on the reader. *)

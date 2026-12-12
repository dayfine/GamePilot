(** ESP training: Dendra's minigame, the Alfornada Gym test, ported from
    [run_esp_training] in
    [VideoGames/PokemonSV/Programs/Farming/PokemonSV_ESPTraining.cpp] in the
    fork, which AutoStory calls once per gym trainer
    ([PokemonSV_AutoStory_Segment_32.cpp], checkpoint 84). It answers each
    emotion Dendra shouts until no bubble comes, and never fails, as the fork's:
    the trainer battle that follows shows whether it won. *)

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

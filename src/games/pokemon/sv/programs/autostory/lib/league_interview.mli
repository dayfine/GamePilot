(** Rika's Pokémon League reception interview
    (PokemonSV_AutoStory_Segment_33.cpp): computes the eight choice-box cursor
    offsets from {!Sv_actions.Game_choice} and {!Sv_actions.Starter_choice} and
    answers them via {!Sv_walk.Walk_and_talk.mash_until_prompt}.

    Where it differs: reads [--options game] and [--options starter] instead of
    probing the HOME title, and does not cycle Q8 across retries. *)

val answers :
  game:Sv_actions.Game_choice.t ->
  starter:Sv_actions.Starter_choice.t ->
  int list
(** The eight interview cursor offsets (Down when positive, Up when negative):
    walked here, academy (Scarlet or Violet), Champion, stronger, Alfornada,
    Tulip, Psychic, and the starter's type. *)

val of_options : Run_options.t -> (int list, string) result
(** {!answers} for the [--options] [game] and [starter] values (defaults:
    Scarlet and Fuecoco). *)

val run :
  options:Run_options.t ->
  name:string ->
  Sv_walk.Walk_and_talk.game_steps ->
  (unit, Engine_run.Failure.cause) result
(** Resolves {!of_options} and answers all eight prompts through
    {!Sv_walk.Walk_and_talk.mash_until_prompt}. *)

(** 00.00-new-game's [new_game] event: the choices it plays, its plan's args
    with the program's options over them, checked. *)

val choices :
  options:Run_options.t ->
  Json_field.obj ->
  (Sv_actions.New_game_choices.t, string) result
(** The args ({!Sv_actions.New_game_choices.of_args}), the options over them,
    then {!Sv_actions.New_game_choices.problem}. *)

val of_checkpoint :
  options:Run_options.t ->
  Sv_engine.Plan.checkpoint ->
  (Sv_actions.New_game_choices.t option, string) result
(** The choices of the checkpoint's [new_game] event, [None] when it has none.
*)

val starts_from_home : Sv_engine.Plan.checkpoint -> bool
(** Whether the checkpoint plays a new game, launched from HOME. *)

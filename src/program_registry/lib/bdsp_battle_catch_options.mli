(** The run options [bdsp.battle_catch] declares on its registry entry: who sets
    the status, False Swipes, chips and walls, which balls, and the turn and
    ball limits. [Bdsp_battle_catch.Battle_catch_options] decodes them. *)

val all : Run_options.declared list
(** Every option, in the order the guide lists them. *)

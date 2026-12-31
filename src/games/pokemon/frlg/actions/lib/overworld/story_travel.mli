(** FRLG AutoStory travel actions: waiting for a looking-around trainer,
    registering/mounting the Bicycle, entering/exiting a Pokemon Center, and
    climbing a waterfall ({!Waterfall}), and Cut from the party menu
    ({!Party_field_move}). *)

val trainer_wait : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Step one tile in [direction] and wait for a looking-around trainer's dialog.
*)

val register_bike : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Register the Bicycle on SELECT from the Key Items pocket. *)

val ride_bike : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Press SELECT to mount (or dismount) the registered Bicycle. *)

val center_enter : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Walk through a Pokemon Center's door and up to Nurse Joy. *)

val center_exit : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Walk from Nurse Joy down to the mat and out of a Pokemon Center. *)

val poster_switch : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Press A on the Game Corner poster switch and clear the stairs scene. *)

val actions :
  Checkpoint_state.t -> (string * Pokemon_engine.Game.game_action) list
(** Travel actions registered on {!Checkpoint_game}. *)

val party_moves_kept : string list
(** Story action names whose cached [party_moves] must stay intact on entry
    (either because the action leaves party moves unchanged, or because it
    consumes the cache and forgets it itself on exit). *)

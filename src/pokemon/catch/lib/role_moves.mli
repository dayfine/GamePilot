(** Which role of a {!Catch_state.policy} a move belongs to: the move slot [m]
    of the Pokémon on the field ([state.active_slot]) against each role's party
    and move slot. One home for the checks {!Catch_runner} counts by and
    {!Foe_condition} allows by. *)

val status_setter :
  Catch_state.role_config option -> Catch_state.t -> int -> bool
(** The given status user's status move. *)

val lasting_status : Catch_state.policy -> Catch_state.t -> int -> bool
(** The main status user's [lasting_status_move]. *)

val status : Catch_state.policy -> Catch_state.t -> int -> bool
(** Either status user's status move, or the lasting one. *)

val wall_heal : Catch_state.policy -> Catch_state.t -> int -> bool
(** The wall's heal move. *)

val setup : Catch_state.policy -> Catch_state.t -> int -> bool
(** The setup move. *)

val chip : Catch_state.policy -> Catch_state.t -> int -> bool
(** False Swipe, the heavy chipper's attack or a chip plan's move. *)

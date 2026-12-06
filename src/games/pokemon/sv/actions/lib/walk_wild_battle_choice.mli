(** What AutoStory's walks do with a wild battle that interrupts them: fight it
    (the default: our lead outlevels the early wilds, and fleeing in a dense
    area is slow and pulls the player back in) or flee at once, as the walks did
    before. *)

(** The two choices. *)
type t =
  | Fight  (** Attack, and flee after 3 turns not won; the default. *)
  | Flee  (** Run at once. *)

val default : t
(** Fight. *)

val key : string
(** ["wild"]. *)

val decl : Run_options.declared
(** The option [wild] ([fight | flee], optional), for the registry entry. *)

val of_options : Run_options.t -> (t, string) result
(** The run's choice, {!default} when not given; [Error] on a value the
    declaration would have refused. *)

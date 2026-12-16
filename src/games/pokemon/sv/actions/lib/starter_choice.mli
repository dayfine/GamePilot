(** The run's starter choice (picking the starter and the League interview), as
    the fork's AutoStory option (PokemonSV_AutoStory.cpp): Sprigatito, Fuecoco
    or Quaxly, Fuecoco when not given (the fork's default). *)

(** The three starters. *)
type t =
  | Sprigatito  (** The grass starter. *)
  | Fuecoco  (** The fire starter, the default. *)
  | Quaxly  (** The water starter. *)

val default : t
(** Fuecoco. *)

val key : string
(** ["starter"]. *)

val decl : Run_options.declared
(** The option [starter] ([sprigatito | fuecoco | quaxly], optional), for the
    registry entry. *)

val given : Run_options.t -> bool
(** Whether the run gives the option. *)

val of_options : Run_options.t -> (t, string) result
(** The run's starter, {!default} when not given; [Error] on a value the
    declaration would have refused. *)

val name : t -> string
(** For the log: ["Fuecoco"]. *)

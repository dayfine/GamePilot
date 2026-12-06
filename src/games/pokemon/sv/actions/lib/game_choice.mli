(** Which of the pair AutoStory plays: Scarlet or Violet, Scarlet when not given
    (the port roadmap builds for Scarlet first). The fork's AutoStory runs on
    either; here 00.00-new-game launches the chosen game's HOME tile, and any
    other checkpoint's first attempt checks by that tile's title that the game
    runs. *)

(** The two games. *)
type t =
  | Scarlet  (** Pokémon Scarlet, the default. *)
  | Violet  (** Pokémon Violet. *)

val default : t
(** Scarlet. *)

val key : string
(** ["game"]. *)

val decl : Run_options.declared
(** The option [game] ([scarlet | violet], optional), for the registry entry. *)

val of_options : Run_options.t -> (t, string) result
(** The run's game, {!default} when not given; [Error] on a value the
    declaration would have refused. *)

val name : t -> string
(** For the log: ["Scarlet"]. *)

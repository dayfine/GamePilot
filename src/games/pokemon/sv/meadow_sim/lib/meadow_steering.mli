(** How a simulated walk steered: how near the wild Pokémon came, how much it
    turned and how early, read from the walk's own log lines. *)

type t = {
  min_clear : float;  (** nearest a wild Pokémon came, beyond contact *)
  deg_turned : float;  (** all the turning the walk asked for *)
  max_turn : float;  (** the widest turn off the recording held, either side *)
  side_switches : int;  (** turns from one side to the other *)
  first_turn_range : float option;
      (** the nearest wild Pokémon's distance when the first turn started *)
  far_turns : int;  (** turns started with no wild Pokémon within 4 s *)
}
(** A run's steering so far. *)

val quiet : t
(** No turn yet, nothing near. *)

val nearest_wild : Meadow_world.t -> float
(** The distance to the nearest wild Pokémon; infinite with none. *)

val turn_of : string -> float option
(** The turn a walk's log line asks for, in degrees, if it asks one. *)

val turned : t -> held:float -> deg:float -> range:float -> t
(** After the walk went from holding [held] to [deg], the nearest wild Pokémon
    [range] away. *)

val passed : t -> Meadow_world.t -> t
(** After a frame of the world, its nearest wild Pokémon measured. *)

val is_turn : string -> bool
(** Whether a walk's log line is a turn: turning, or running from a "!". *)

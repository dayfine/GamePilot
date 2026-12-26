(** A wild Pokémon that has noticed the player and runs at it: how near it comes
    to a walk that turns away. Distances are seconds of running, turns degrees,
    positive to the right. GamePilot's own. *)

type runner = {
  from : Overworld_camera.pokemon;
      (** where it stands, along the unturned stick *)
  held : float;  (** the turn the walk holds until a new one takes effect *)
  turn : float -> after:float -> float;
      (** the turn a way so turned holds after this long ({!Free_way.turn}) *)
}
(** The Pokémon, and how the walk runs. *)

val contact_s : runner -> float -> float
(** When it reaches a walk that turns by this many degrees, in seconds; infinity
    when it does not. *)

val clears : runner -> float -> bool
(** Whether it stays far enough off for no battle to start. *)

val clears_standing : runner -> float -> bool
(** Whether the walk passes outside {!Dodge_ways.clearance} of the place it
    stands at now, should it not run after all. *)

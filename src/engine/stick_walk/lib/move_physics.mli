(** How a game answers one move method held on the stick, in its map's units, as
    measured on the console: what {!Map_leg} needs to turn a distance into a
    hold and to judge a read. One value per game and method; each number's
    measurement is written beside the value. *)

type t = {
  speed : float;
      (** Map units a second with the stick held: a leg's hold is its distance
          over this. *)
  arrive_within : float;
      (** A read this close to the target is there, whatever the waypoint's stop
          radius: the position reader's precision. *)
  corrections : int;
      (** Walks after the first before a read still off is [Off_target]: how far
          the game drifts from a planned hold. *)
}
(** One method's measured answer in one game. *)

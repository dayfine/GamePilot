(** The wild Pokémon a overworld walk has seen, kept on the ground along its
    line after they leave the view, with the speed each walks at. GamePilot's
    own.

    A place is ([along], [across]): seconds of running along the walk's line
    from the leg's start, and to its right. *)

type axis = {
  pos : float;
  vel : float;
  pp : float;  (** the place's variance *)
  pv : float;  (** place and speed's covariance *)
  vv : float;  (** the speed's variance *)
}
(** One axis of a track's constant-speed Kalman filter. *)

type track = {
  along : float;
  across : float;
  hits : int;  (** sightings so far *)
  unseen_ms : float;  (** since the last *)
  moving : float * float;
      (** its speed along and across the line; none until the speed stands out
          of its own uncertainty *)
  sigma : float;  (** how far off its place may be, one standard deviation *)
  speed_sigma : float;  (** the same for its speed *)
  a : axis;  (** the filter along the line *)
  c : axis;  (** across it *)
}
(** One Pokémon the walk has seen: where it stands, how sure, how it moves. *)

val standing : along:float -> across:float -> hits:int -> track
(** A track at a place, known to stand still. *)

val speed : walk:float * float -> track -> float * float
(** The speed to plan with, for the walk at [walk] (along, across): [moving], or
    sooner, once it stands out by one sigma, the speed of one coming at the
    walk. *)

val confirm_hits : int
(** Sightings a track needs to be believed. *)

val confirmed : track -> bool
(** Seen twice: a lone frame's blob is not acted on. *)

val seen :
  ?from:float * float -> track list -> (float * float) list -> track list
(** The tracks after a frame's sightings at these places, seen by the walk at
    [from] (along, across): one within a track's gate, which widens with its
    distance, is that Pokémon again (the likeliest); the others, new tracks. *)

val moved : walk:float * float -> dt_ms:float -> track list -> track list
(** The tracks [dt_ms] on, each moved by its speed, with the walk now at [walk]
    (along, across): passed ones, and ones not seen again for long enough
    (sooner when the camera should show them), forgotten. *)

val ms_per_s : float
(** Milliseconds a second. *)

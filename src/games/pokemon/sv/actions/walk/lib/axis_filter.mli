(** One axis of a wild Pokémon's track: a constant-speed Kalman filter of its
    place, for {!Pokemon_tracks}. Places are in seconds of running. *)

type t = {
  pos : float;
  vel : float;
  pp : float;  (** the place's variance *)
  pv : float;  (** place and speed's covariance *)
  vv : float;  (** the speed's variance *)
}
(** A place and a speed, and how sure both are. *)

val fresh : float -> float -> t
(** At a place seen once, with that variance: its speed unknown, up to a
    Pokémon's walk. *)

val predict : dt:float -> t -> t
(** [dt] seconds on. *)

val update : t -> float -> float -> t
(** Seen at a place, with that variance. One far off the prediction changed
    pace: its speed is opened up again, so the next sightings set it at once. *)

val turned : c:float -> s:float -> t -> t -> t * t
(** Both axes of a plane turned by the angle with this cosine and sine. The
    rotation's shares of the two variances; what the axes then know of each
    other is not kept, and lines turn little from one to the next. *)

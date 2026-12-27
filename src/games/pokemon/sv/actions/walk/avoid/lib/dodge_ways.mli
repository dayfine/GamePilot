(** How near the ways a walk may take now come to the wild Pokémon it has seen
    and to ground not to run on. A way is straight, turned from the unturned
    stick; or the walk's own, along its line. Distances are seconds of running.
    GamePilot's own. *)

type t = {
  at : float * float;  (** the walk's place on the walk's plane *)
  heading : float;  (** where the unturned stick runs *)
  pace : float * float;  (** {!Player_pace.speed} *)
  tracks : Pokemon_tracks.track list;  (** the confirmed ones count *)
  rocks : Rock_room.points;  (** ground not to run on, as seen *)
  known : Rock_room.points;
      (** ground known not to be run on, judged over {!horizon} *)
}
(** The walk and what is around it. *)

val clearance : float
(** How far from a wild Pokémon's middle a way keeps the player's. *)

val horizon : float
(** How far ahead a way is judged, seconds of running. *)

val ending_horizon : float
(** How many seconds the walk's own way must be clear for before a dodge ends;
    longer than {!horizon}, which other ways are judged over. *)

val all_passed : t -> bool
(** Whether every believed Pokémon is behind the walk and out of the picture: a
    dodge from them is over, and none is begun. False when there is none, as one
    lost from the picture may still be beside the walk. *)

val pokemon_room : ?horizon:float -> t -> float -> float
(** By how much the way turned by this many degrees stays outside {!clearance}
    of every Pokémon, both if each stands where it is and if it moves on at the
    speed read: the smaller of the two. Negative when it comes inside; one the
    way only leaves behind asks nothing. *)

val line_room : ?horizon:float -> t -> (float -> float * float) -> float
(** {!pokemon_room} of a way that is not straight: where it is this many seconds
    from now. *)

val room : t -> (float -> float * float) -> float
(** The smaller of {!line_room} and the same from ground not to run on, which
    needs less. *)

val crosses_in_front : t -> float -> bool
(** Whether the way turned so passes in front of a walking Pokémon, within twice
    {!clearance}: it comes nearest while that one still comes on at it. *)

val room_at : t -> after:float -> float * float -> float
(** The room of a place on the walk's plane so long from now: the distance to
    the nearest believed Pokémon or rock, less what it needs. A walking Pokémon
    counts both where it is now and where it will be then. *)

val known_room :
  Rock_room.points -> Sv_motion.Walk_pose.t -> horizon:float -> float -> float
(** The least room from known ground of the straight way turned by this many
    degrees, looked along for [horizon] seconds of running: {!Rock_room.along},
    less what known ground needs. Negative when too near. *)

val several : t -> bool
(** Two or more Pokémon are believed, one just passed among them. *)

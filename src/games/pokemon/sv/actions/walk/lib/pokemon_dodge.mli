(** Steering a meadow walk wide of the wild Pokémon in view. GamePilot's own:
    the rule a person follows when crossing Area Zero's meadow by hand, a short
    turn away from a Pokémon on the path and the same turn back once past it.

    Distances are seconds of running; a turn is in degrees, positive to the
    right of where the walk's stick points. *)

type pokemon = Meadow_camera.pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

val ground_position : Sv_readers.Meadow_pokemon.sighting -> pokemon option
(** {!Meadow_camera.ground_position}. *)

type t
(** Where the walk is against its line, integrated from every stick held: the
    left stick's run, turned by the walk's turn, along the camera's heading, and
    the right stick's turn of that heading ({!Recorded_path}). *)

val on_path :
  ?hazards:Plane_hazards.t -> ?goal_side:float -> Recorded_path.t -> t
(** A walk that has not turned yet, at the start of its recording's path: its
    detours end at the path's end point. Its turns keep their room from
    [hazards] ({!Plane_hazards.keep}; none by default); a dodge to the side of
    [goal_side] (1 right, -1 left: where the way turns next) costs 10 degrees
    less than one away from it. *)

val on_line : t
(** A walk that has not turned yet, on a line with no end. *)

val start : length:float -> t
(** {!on_path} a straight line [length] seconds of running long. *)

val to_end_ms : t -> float
(** How long the run to the line's end point takes from where the walk is, in
    ms; to the line itself when it has no end. *)

val reckoned : t -> Recorded_path.point
(** Where the walk reckons it is on its path's plane: along the path's start
    heading and to its right, seconds of running. *)

val off_line : t -> float
(** Seconds of running to the right of the walk's line (the path's nearest
    part); negative to the left. *)

val seen_rocks : t -> pokemon list -> t
(** The walk after a frame that shows ground not to run on (a rock, a wall, a
    drop's edge) at these places from the player; kept until passed. *)

val clear_of_ground : t -> float -> float
(** The turn nearest this one whose way keeps clear of the ground seen and keeps
    its room from the hazards known; with none clear of both, of the hazards;
    with none of those, the one that keeps most room. *)

val escape_room : t -> float -> float
(** How a run from a "!" turned by this much keeps 1 s off every hazard known
    over the 2 s it is held, or at least comes no nearer one it is already
    within 1 s of: not negative when it does ({!Plane_hazards.margin});
    [infinity] with none. *)

val seen : t -> pokemon list -> t
(** The walk after a frame's Pokémon: a turn away from one on the path is
    remembered, to be held for a second after the last frame that asked it. *)

val turn : t -> pokemon list -> float
(** The turn to hold now: the one nearest the way back to the line whose path
    keeps outside every Pokémon's contact and margin ({!safety}) for the next 2
    s, each moving on at its own speed, and never heads into a hazard known.
    With none seen: back to the line by pursuit ({!Walk_pose.to_line}); on the
    line, along it. *)

val to_line : t -> float
(** The turn back onto the line by pursuit ({!Walk_pose.to_line}), up to a
    quarter turn. *)

val to_end : t -> float
(** The turn that heads straight for the leg's end point from where the walk is,
    behind it if the walk ran past, in whole steps of turn. *)

val progress : deg:float -> ms:float -> float
(** How much of the recording [ms] of running turned by [deg] uses up, in ms of
    running straight: at least a share of [ms], so a walk turned aside for long
    still ends by its clock. *)

val moved :
  ?camera_turn:float ->
  ?stick:float * float ->
  t ->
  dt_ms:float ->
  deg:float ->
  t
(** The walk after [dt_ms] with the left [stick] (default straight up) turned by
    [deg], the camera turning [camera_turn] degrees meanwhile (default none): it
    runs at the stick's tilt, not at all under 0.2. *)

val along : stick:float * float -> pokemon -> pokemon
(** A Pokémon as seen along the stick's direction instead of the camera's: a
    walk's path runs where its stick points. *)

val nearest : pokemon list -> pokemon option
(** The Pokémon nearest the player. *)

val clear_of : pokemon -> float
(** The turn that passes one standing Pokémon ahead outside its {!safety},
    however near it is: 0 when the path already does, or when it stands behind.
*)

type safety = {
  contact : float;  (** centres this near: a battle starts *)
  margin : float;  (** kept beyond contact, about 2.5 player widths *)
}
(** How near a Pokémon the path may pass: player and Pokémon are discs on the
    ground, and a pass must stay [margin] outside [contact]. *)

val safety : safety
(** The walk's. *)

val turned : float -> float * float -> float * float
(** The stick turned by this many degrees, clockwise as seen from above. *)

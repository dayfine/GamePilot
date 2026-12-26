(** Steering a overworld walk wide of the wild Pokémon in view. GamePilot's own:
    the rule a person follows when crossing Area Zero's overworld by hand, a
    short turn away from a Pokémon on the path and the same turn back once past
    it.

    Distances are seconds of running; a turn is in degrees, positive to the
    right of where the walk's stick points. *)

type pokemon = Overworld_camera.pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

val ground_position : Sv_readers.Overworld_pokemon.sighting -> pokemon option
(** {!Overworld_camera.ground_position}. *)

type t
(** Where the walk is against its line, integrated from every stick held: the
    left stick's run, turned by the walk's turn, along the camera's heading, and
    the right stick's turn of that heading ({!Sv_nav.Recorded_path}). *)

val on_path :
  ?at:Sv_nav.Recorded_path.point -> ?turned:float -> Sv_nav.Recorded_path.t -> t
(** A walk that has not turned yet, at the start of its recording's path or [at]
    this place on its plane: its detours end at the path's end point. *)

val on_line : t
(** A walk that has not turned yet, on a line with no end. *)

val start : length:float -> t
(** {!on_path} a straight line [length] seconds of running long. *)

val to_end_ms : t -> float
(** How long the run to the line's end point takes from where the walk is, in
    ms; to the line itself when it has no end. *)

val off_line : t -> float
(** Seconds of running to the right of the walk's line (the path's nearest
    part); negative to the left. *)

val pose : t -> Sv_nav.Walk_pose.t
(** The walk against its line. *)

val rocks : t -> Rock_room.points
(** The ground not to run on that was seen, on the line's plane. *)

val line_from_here : t -> left:float -> t
(** {!Sv_nav.Walk_pose.line_from_here}: the Pokémon and the ground stay where
    they are. *)

val seen_rocks : t -> pokemon list -> t
(** The walk after a frame that shows ground not to run on (a rock, a wall, a
    drop's edge) at these places from the player; kept until passed. *)

val clear_of_ground : t -> float -> float
(** The turn nearest this one whose way keeps clear of the ground seen. *)

val seen : t -> pokemon list -> t
(** The walk after a frame's Pokémon: a turn away from one on the path is
    remembered, to be held for a second after the last frame that asked it. *)

val avoiding : t -> bool
(** Whether at least one confirmed wild Pokémon track is active. *)

val turn : t -> pokemon list -> float
(** The turn to hold now: the one nearest the way back to the line whose path
    keeps outside every Pokémon's contact and margin ({!safety}) for the next 2
    s, each moving on at its own speed. With none seen: back to the line by
    pursuit ({!Sv_nav.Walk_pose.to_line}); on the line, along it. *)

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
(** The smallest turn within +/-45 degrees that passes one standing Pokémon
    ahead outside its roomy {!safety} (falling back to the widest margin within
    +/-45 degrees when none does): 0 when straight ahead already clears it, or
    when it stands behind. *)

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

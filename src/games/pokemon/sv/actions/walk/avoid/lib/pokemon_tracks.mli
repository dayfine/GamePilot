(** The wild Pokémon a walk has seen, kept where they stand on the walk's plane
    after they leave the view, with the speed each walks at. GamePilot's own.

    A place is ([along], [across]): seconds of running along the plane's heading
    0, and to the right of it ({!Sv_motion.Plane_frame}). *)

type axis = Axis_filter.t = {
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
  unseen_for : Units.Time_duration.t;  (** since the last, or a glimpse of it *)
  unsure_for : Units.Time_duration.t;
      (** since the last, whatever was glimpsed *)
  seen_for : Units.Time_duration.t;  (** from the first to the last *)
  sigma : float;  (** how far off its place may be, one standard deviation *)
  speed_sigma : float;  (** the same for its speed *)
  axes : float;  (** the filters' heading: the camera's at the last look *)
  a : axis;  (** the filter along that heading *)
  c : axis;  (** across it *)
  last_at : float * float;  (** its place when it was seen last *)
  sure : bool;
      (** believed from one sighting: its reader takes no friend and no item for
          a Pokémon *)
  friendly : bool;
      (** a companion walking along, tracked in continuity so its sightings are
          not taken for a wild Pokémon to dodge *)
}
(** One Pokémon the walk has seen: where it stands, how sure, how it moves. *)

val standing : along:float -> across:float -> hits:int -> track
(** A track at a place, known to stand still. *)

val confirm_hits : int
(** Sightings a track needs to be believed. *)

type scale
(** How sightings are placed, which says how sure a place is, what the camera
    shows, and how long a track is believed and kept. *)

val by_tilt : scale
(** For places by {!Sv_walk_live.Tilted_camera}. A track is believed only once
    its sightings are spread over a moment, and forgotten sooner out of view. *)

val speed :
  scale:scale ->
  ?pace:float * float ->
  walk:float * float ->
  track ->
  float * float
(** The speed on the plane, for the walk at [walk]: none until it stands out of
    its uncertainty, sooner for one coming at the walk; with {!by_tilt} by more,
    and none in a track's first moment. {!Player_pace.beyond} [pace] says how
    much of it has to, without [pace] all; the speed given is the whole one. *)

val confirmed : scale:scale -> track -> bool
(** Seen {!confirm_hits} times, with {!by_tilt} also over a moment, or once when
    [sure]: another lone frame's blob is not acted on. *)

val seen :
  scale:scale ->
  from:Sv_motion.Plane_frame.t ->
  ?sure:(float * float) list ->
  ?companions:(float * float) list ->
  track list ->
  (float * float) list ->
  track list
(** The tracks after a frame's sightings, seen from [from]: sightings within a
    track's gate or line of sight update it; others start new tracks. [sure]
    sightings are believed at once and never match friendly tracks; [companions]
    are placed as friendly tracks whose later sightings are absorbed. *)

val glimpsed : scale:scale -> track list -> (float * float) list -> track list
(** A believed track with one of these places at its own is not forgotten for
    now: something is still there, if not read as a Pokémon. *)

val moved :
  scale:scale ->
  from:Sv_motion.Plane_frame.t ->
  dt:Units.Time_duration.t ->
  track list ->
  track list
(** The tracks [dt] on, each moved by its speed, with the player now at [from]:
    passed ones, and ones not seen again for long enough (sooner when the camera
    should show them), forgotten. *)

val carried :
  from:Sv_motion.Plane_frame.t ->
  onto:Sv_motion.Plane_frame.t ->
  track list ->
  track list
(** The tracks when the walk's plane is laid anew: each is seen from [onto], and
    moves, as it was from [from]. *)

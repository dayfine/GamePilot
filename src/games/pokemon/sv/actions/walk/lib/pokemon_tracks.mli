(** The wild Pokémon a walk has seen, kept on the ground along its line after
    they leave the view, with the speed each walks at. GamePilot's own.

    A place is ([along], [across]): seconds of running along the walk's line
    from the leg's start, and to its right. *)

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
  unseen_ms : float;  (** since the last, or a glimpse of it *)
  unsure_ms : float;  (** since the last, whatever was glimpsed *)
  seen_over_ms : float;  (** from the first to the last *)
  sigma : float;  (** how far off its place may be, one standard deviation *)
  speed_sigma : float;  (** the same for its speed *)
  a : axis;  (** the filter along the line *)
  c : axis;  (** across it *)
  last_at : float * float;  (** its place when it was seen last *)
  sure : bool;
      (** believed from one sighting: its reader takes no friend and no item for
          a Pokémon *)
}
(** One Pokémon the walk has seen: where it stands, how sure, how it moves. *)

val standing : along:float -> across:float -> hits:int -> track
(** A track at a place, known to stand still. *)

val confirm_hits : int
(** Sightings a track needs to be believed. *)

type scale
(** How sightings are placed, which says how sure a place is, what the camera
    shows, and how long a track is believed and kept. *)

val fixed : scale
(** Places by {!Overworld_camera}: the default. *)

val by_tilt : scale
(** Places by {!Tilted_camera}. A track is believed only once its sightings are
    spread over a moment, and forgotten sooner out of view. *)

val speed : ?scale:scale -> walk:float * float -> track -> float * float
(** The speed to plan with, for the walk at [walk] (along, across): none until
    it stands out of its own uncertainty, sooner for one coming at the walk.
    With {!by_tilt} it must stand out by more, and none counts in a track's
    first moment: far places wobble by more than a Pokémon walks. *)

val confirmed : ?scale:scale -> track -> bool
(** Seen {!confirm_hits} times, with {!by_tilt} also over a moment, or once when
    [sure]: another lone frame's blob is not acted on. *)

val seen :
  ?scale:scale ->
  ?from:float * float ->
  ?sure:(float * float) list ->
  track list ->
  (float * float) list ->
  track list
(** The tracks after a frame's sightings, seen by the walk at [from] (along,
    across): one within a track's gate is that Pokémon again; with {!by_tilt} so
    is one on the line of sight to a track not seen now. The others are new.
    Those at [sure], given beside the others, are believed at once. *)

val glimpsed : ?scale:scale -> track list -> (float * float) list -> track list
(** A believed track with one of these places at its own is not forgotten for
    now: something is still there, if not read as a Pokémon. *)

val moved :
  ?scale:scale -> walk:float * float -> dt_ms:float -> track list -> track list
(** The tracks [dt_ms] on, each moved by its speed, with the walk now at [walk]
    (along, across): passed ones, and ones not seen again for long enough
    (sooner when the camera should show them), forgotten. *)

val on_new_line :
  at:float * float ->
  heading:float ->
  onto:float * float ->
  track list ->
  track list
(** The tracks on the plane of a new line along [heading] (degrees, positive
    right), where the player at [at] on this one is at [onto]: each stands and
    moves as before. *)

val ms_per_s : float
(** Milliseconds a second. *)

(** A walk to a point on an area's plane (the [*.plane.json] beside the
    program's plans): seconds of running from where the walk starts, x to the
    right of the start's camera heading, y along it, headings in degrees
    clockwise from y. The walk heads for each point in turn on its own place,
    integrated from the sticks it sends, and fixes that place from far
    landmarks' bearings when a fled battle leaves it in doubt. Past the last
    point an optional approach finds the spot's key frames, looking round when
    they do not show, and walks in. GamePilot's own: the fork walks Area Zero by
    a trained object detector's landmarks. *)

type point = { x : float; y : float }
(** A point on the plane, in seconds of running. *)

type landmark = {
  id : string;  (** the plane's landmark id *)
  at : point;  (** where it stands on the plane *)
  error : float;  (** how far off [at] may be, seconds of running *)
  reference : Keyframe_gate.reference;
      (** its picture, matched to the frame by the key-frame probe *)
  at_deg : float;
      (** where the landmark stands in its picture, degrees right of the
          picture's middle *)
}
(** A far landmark whose bearing places the walk. *)

type approach = {
  look : Keyframe_gate.reference list;
      (** the spot's pictures looked for, standing, before the walk in: the
          first that holds sets the heading, its [yaw_deg] window's middle
          wanted *)
  gate : Keyframe_gate.t;  (** the walk in stops once this holds *)
  walk_in_ms : int;  (** the most the walk in runs *)
}
(** The spot's key frames, the hand over from the plane to the pictures. *)

(** What a hazard of the plane is. *)
type hazard_kind =
  | Rock  (** an area the walk slides along: its outline, closed *)
  | Drop  (** a line fallen over: a rim *)
  | Wall  (** a line slid along *)

type hazard = { id : string; kind : hazard_kind; points : point list }
(** A hazard as the plane file draws it: a polyline, or a rock's outline. *)

val hazard_kind_of_name : string -> hazard_kind option
(** ["rock"], ["drop"] or ["wall"], as the plane file writes it. *)

type t = {
  from : point;  (** where the walk starts *)
  from_heading : float;  (** the camera's heading there *)
  via : point list;  (** points passed through first, in order *)
  goal : point;
  within : float;  (** a point counts as reached this near, seconds *)
  landmarks : landmark list;
  approach : approach option;
  hazards : hazard list;
      (** the plane's rocks, rims and walls: the walk keeps off them *)
}
(** A walk to [goal] through [via]. *)

val check : t -> (t, string) result
(** [Error] for a [within] not above 0, a landmark with a negative error, more
    than 8 landmark or approach pictures, an approach walking in no time, or a
    hazard of fewer than 2 points. *)

val distance : point -> point -> float
(** Seconds of running between two points. *)

val bearing : point -> point -> float
(** The heading from the first point to the second, degrees clockwise from y. *)

val wrap : float -> float
(** An angle brought into [(-180, 180]]. *)

val length : t -> float
(** The straight distance through [via] to [goal], seconds of running. *)

val time_limit_ms : t -> float
(** 1.5 times {!length}, in ms: the most the walk runs, battles left out. *)

val to_string : t -> string
(** The goal, its points and landmarks, for a plan's summary. *)

(** A walk to a point over an area's plane, which is measured in seconds of
    running from a start: x to the right and y along the heading there, headings
    in degrees clockwise from y. *)

type pose = { x : float; y : float; heading : float }
(** A place on the plane and the camera's heading there. *)

type point = { x : float; y : float }
(** A point on the plane, in seconds of running. *)

(** What a hazard of the plane is. *)
type hazard_kind =
  | Rock  (** an area the walk slides along: its outline, closed *)
  | Drop  (** a line fallen over: a rim *)
  | Wall  (** a line slid along *)

type hazard = { id : string; kind : hazard_kind; points : point list }
(** A hazard as the ground's file draws it: a polyline, or a rock's outline. *)

val hazard_kind_of_name : string -> hazard_kind option
(** ["rock"], ["drop"] or ["wall"], as the ground's file writes it. *)

(** What the ground is made of: a wild Pokémon is looked for as what stands out
    from it. *)
type floor =
  | Lawn  (** grass, with earth, sand and rock between *)
  | Cave  (** the blue stone of Area Zero's cave *)

val floor_of_name : string -> floor option
(** ["lawn"] or ["cave"], as the ground's file writes it. *)

(** From where on the ground is level to the walk's end. *)
type level_ground =
  | Nowhere  (** from no place the route names *)
  | After of int  (** once so many of {!places} are behind *)

(** What tells where the player is while the walk runs. *)
type read_by =
  | Maps of { set : string }
      (** maps of points found in the picture; [set] is the id of the set the
          route is drawn on, a digest of its files *)

type t = {
  read_by : read_by;
  from : pose;  (** where the player stands at the start *)
  via : point list;  (** run through first, in order *)
  goal : point;
  floor : floor;
  hazards : hazard list;  (** the known rocks, drops and walls *)
  level_ground : level_ground;
  unplaced_ms : float;
      (** the longest to run on with no place believed: then the walk fails *)
  described : Described_route.t;  (** the walk as a person would describe it *)
}
(** A walk to [goal] through [via]. *)

val places : t -> point list
(** [via], then [goal]. *)

val distance : point -> point -> float
(** Seconds of running between two points. *)

val bearing : point -> point -> float
(** The heading from the first point to the second, degrees clockwise from y. *)

val further : point -> heading:float -> by:float -> point
(** The point so many seconds of running from this one at this heading; behind
    it when [by] is negative. *)

val wrap : float -> float
(** An angle brought into (-180, 180\]. *)

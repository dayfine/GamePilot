(** A walk's heading kept on key frames: waypoint pictures from a hand drive,
    each matched to the frame by [core.keyframe_match@1] while the walk's
    recording is within its window, and the heading the good runs read against
    it there. The walk taps the camera back when the measured heading is more
    than [tolerance_deg] off, and after a fled battle turns the camera to the
    nearest waypoint first. The daemon measures; the windows and headings are
    the plan's. GamePilot's own: the fork walks Area Zero by a trained object
    detector's landmarks. *)

type waypoint = {
  image : string;  (** the picture's file under the SV landmark assets *)
  min_inliers : int;  (** at least this many RANSAC inliers to steer on it *)
  scale : Keyframe_gate.window option;
      (** frame to picture scale it steers within; [None]: any *)
  from_ms : int;  (** the recording's ms from which it steers *)
  until_ms : int;  (** and to which *)
  heading_deg : float * float;
      (** the heading wanted against the picture ({!Keyframe_gate.yaw_deg}) at
          [from_ms] and at [until_ms], straight between: the good runs' *)
  tolerance_deg : float;  (** no tap while the heading is this close *)
  hold_until_next : bool;
      (** past [until_ms] it steers on while it holds, until a later waypoint
          has held: a walk that fell behind its recording is still steered *)
}
(** One waypoint picture and where on the recording it steers. *)

type t = { waypoints : waypoint list; reaim : bool; reaim_at_start : bool }
(** The waypoints in recording order; [reaim]: after a fled battle the camera is
    turned to the nearest one before the walk goes on; [reaim_at_start]: after
    any leading standing turn, re-aims onto the start waypoint before walking.
*)

type correction = { waypoint : int; heading_deg : float; off_deg : float }
(** A reading's verdict: waypoint [waypoint] (its index) holds, the frame's
    heading against it is [heading_deg], [off_deg] right of the wanted one. *)

val check : t -> (t, string) result
(** [Error] for no waypoint, a window ending before it starts, a negative
    [min_inliers] or tolerance, or an upside-down scale window. *)

val references : t -> Keyframe_gate.reference list
(** The waypoints as references for the key-frame probe, in order, with no
    heading window. *)

type turned = from_ms:float -> to_ms:float -> float
(** The recording's own camera turn, right positive, between two of its ms. *)

val wanted_deg : waypoint -> turned:turned -> at_ms:float -> float
(** The heading wanted [at_ms] into the recording: [heading_deg] straight
    between the window's ends; outside the window the nearer end's, turned as
    the recording's camera turns from there. *)

val read :
  t ->
  reached:int ->
  turned:turned ->
  at_ms:float ->
  Keyframe_gate.hit list ->
  correction option
(** The latest waypoint that steers [at_ms] (in its window, or past it with
    [hold_until_next] while no waypoint after it has held: [reached], the latest
    that held, is not past it) and whose fit holds (one hit per waypoint, in
    order), with the frame's heading against it. *)

val read_waypoint :
  t ->
  int ->
  turned:turned ->
  at_ms:float ->
  Keyframe_gate.hit list ->
  correction option
(** As {!read} for waypoint [i] alone, its window aside: a re-aim's reading. *)

val turn_deg : t -> correction -> float option
(** The camera turn that brings the heading back, right positive, when it is
    more than the waypoint's tolerance off. *)

val reading_lag_ms : float
(** How long after a tap's settle a reading is still from before it: 1 s, run
    99.56-1's 0.8 to 1.2 s. *)

val deadband_deg : float
(** 5: a heading this close is left alone. *)

val steer_deg : t -> correction -> float option
(** The tap a running walk makes: {!turn_deg} halved, none within 5 degrees, 15
    at most either way, so a reading late or off by up to twice does not swing
    the heading. *)

val probe_gate : Keyframe_gate.t option -> t option -> Keyframe_gate.t option
(** The pictures a walk's key-frame probe matches, as one gate: the end gate's
    references, then the waypoints'. *)

val gate_hits :
  Keyframe_gate.t option -> Keyframe_gate.hit list -> Keyframe_gate.hit list
(** Of {!probe_gate}'s fits, the end gate's; none without one. *)

val steer_hits :
  Keyframe_gate.t option -> Keyframe_gate.hit list -> Keyframe_gate.hit list
(** Of {!probe_gate}'s fits, the waypoints'. *)

val nearest : t -> at_ms:float -> int
(** The waypoint whose window is nearest [at_ms] (within it: distance 0; ties to
    the later one), for a re-aim after a battle. *)

val tap_ms : rate_deg_per_ms:float -> float -> int
(** The right-stick hold that turns the camera by this many degrees at the rate,
    a short tap's loss made up ({!Camera_turn.hold_ms}), at least 40 ms and at
    most 450 ms. *)

val off_text : t -> correction -> string
(** The waypoint and how far off it reads, for the log. *)

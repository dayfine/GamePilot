(** One frame of a wide-gap walk ({!Dodge_sticks}): what it shows, and the turn
    it asks for from the ground ahead, the wild Pokémon in view, a "!" and a
    followed landmark. GamePilot's own. *)

type seen = {
  pokemon : Sv_readers.Meadow_pokemon.sighting list;
      (** The wild Pokémon in the walking camera's view. *)
  landmark : Camera_aim.sighting list;
      (** A followed landmark's placements; none when none is followed. *)
  ground : Sv_readers.Ground_ahead.t option;
      (** The ground ahead in the map-like view, when the walk reads it. *)
  marks : Sv_readers.Alert_mark.mark list;
      (** The "!" of the Pokémon that have noticed the player. *)
  curious : Sv_readers.Curious_mark.mark list;
      (** The "?" of the Pokémon about to come at the player. *)
  rocks : Meadow_camera.pokemon list;
      (** Ground not to run on (rock, wall, a drop's edge) in the walking view,
          placed from the player like a Pokémon's feet; none until a reader
          gives them. *)
  keyframe : Sv_rules.Keyframe_gate.hit list option;
      (** The key-frame probe's fits, one per reference, when the walk has a
          ["keyframe"] end. *)
}
(** What a frame of the race shows. *)

type state = {
  gap : Pokemon_dodge.t;
  alert : Alert_escape.t;
  deg : float;  (** the turn the batch is sent with *)
  lead_deg : float;
      (** brief left-stick lead angle held only during a camera-steer RStick
          turn for instant dodge response before straightening to (0, +1) *)
  alert_turn : bool;
      (** true while executing a camera-steered escape from a "!" mark so the
          same mark cannot re-trigger another turn before the camera settles *)
  battles : int;
  tail_left : int;  (** ms the walk may still run past its recording *)
  tail : bool;  (** whether this batch is that run *)
  tap : Walk_camera_taps.tap option;  (** laid over the batch's sticks *)
  tap_ready_at : float;  (** no tap judged before *)
  blind_until : float;  (** no sighting placed before: the camera swings *)
  fled_at : float option;  (** when the last battle was fled *)
  played_ms : int;  (** the recording's ms played before the batch *)
  steered : bool;  (** whether [tap] is a key-frame steering tap *)
  steered_on : Sv_rules.Keyframe_gate.hit list option;
      (** the key-frame reading the last steering tap answered *)
}
(** A wide-gap walk between batches. *)

type setup = {
  avoid : bool;
  camera_steer : bool;
      (** dodge by turning the camera with the right stick while holding the
          left stick straight forward, avoiding sideways auto-follow drift *)
  hazards : Plane_hazards.t;
      (** the plane's, in the recording's frame: turns keep their room *)
  goal_side : float;  (** the way's next turn: 1 right, -1 left, 0 none *)
  reckoned : Pokemon_dodge.t option ref;
      (** the walk's place after the last batch *)
  lanes : bool;
  rim : float;
  follow : Walk_camera_taps.follow option;
  arrive_x_px : int option;
  keyframe : Sv_rules.Keyframe_gate.t option;
  streak : Sv_rules.Keyframe_gate.streak ref;
      (** the gate's readings in a row, kept across batches *)
  yaw : Sv_rules.camera_yaw;  (** how the right stick turns the camera *)
  steer : Sv_rules.Keyframe_steer.t option;
      (** waypoint key frames the camera is kept on; their fits follow the
          gate's in [seen.keyframe] ({!Sv_rules.Keyframe_steer.probe_gate}) *)
  total_ms : int;  (** the recording's length *)
  recording : Sv_rules.Walk_args.stick_move list;  (** the whole recording *)
  steer_reached : int ref;
      (** the latest waypoint whose fit has held, kept across batches; -1 before
          the first *)
}
(** The walk's options: Pokémon avoidance, ground lanes along a rim, a followed
    landmark, the x past which that landmark ends the walk, and a key-frame gate
    that ends it. *)

type watch = {
  mutable gap : Pokemon_dodge.t;
  mutable alert : Alert_escape.t;
  mutable seen_at : float;
  mutable want : float;
  mutable tap : Walk_camera_taps.tap option;
  mutable ground : Sv_readers.Ground_ahead.t option;
  mutable arrived : bool;
  mutable steer :
    (Sv_rules.Keyframe_steer.correction * Sv_rules.Keyframe_gate.hit list)
    option;
      (** the steering tap's reading, when [tap] is one *)
}
(** What a batch's frames add up to: the walk's place off its line, the turn and
    tap the last frame asked for (toward the followed landmark, or back onto the
    waypoint key frames' heading), and whether the walk arrived: the followed
    landmark showed past [arrive_x_px], or the key-frame gate held. *)

val still : float
(** A stick this small is a pause in the recording: nothing is run at. *)

val min_cam_turn_deg : float
(** Minimum turn angle that triggers a right-stick camera steering curve. *)

val presses : float -> Sv_rules.Walk_args.stick_move list -> Wire.command list
(** The moves turned by this many degrees, as presses. *)

val turned : setup -> Sv_rules.Keyframe_steer.turned
(** The recording's own camera turn between two of its ms. *)

val recording_ms : state -> start:float -> t_ms:float -> float
(** The recording's ms at [t_ms] of a batch sent at [start]: the way made along
    the line, as the batch's time left is reckoned. *)

val on_frame :
  setup ->
  watch ->
  start:float ->
  state:state ->
  pose_moves:Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list ->
  t_ms:float ->
  seen ->
  bool
(** A frame of a batch sent at [start]: [watch] updated, and whether to stop the
    batch for another turn or tap. The walk's pose turns with [pose_moves]'
    right stick: the batch's moves less a steering tap. *)

val turn_text : watch -> left:int -> at_ms:float -> string
(** The turn the watch asks for, for the log. *)

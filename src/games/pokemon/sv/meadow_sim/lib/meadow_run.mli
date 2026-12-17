(** A steered walk's legs played in the simulated meadow by the real walk code
    ({!Sv_walk.Dodge_sticks}), its readers fed from {!Meadow_view} a few frames
    late, and the outcome counted. *)

type leg = {
  name : string;
  moves : Sv_rules.Walk_args.stick_move list;
  steered : bool;  (** the event asks for [dodge_pokemon] *)
  follow : Meadow_follow.far option;  (** the landmark the camera follows *)
  keyframe : Sv_rules.Keyframe_gate.t option;  (** its ["end": "keyframe"] *)
  steer : Sv_rules.Keyframe_steer.t option;  (** its ["keyframe_steer"] *)
}
(** A plan event's timed sticks. *)

type battle = Meadow_run_state.battle = {
  at_ms : float;
  with_ : string;
  leg : string;
  seen_before : int;
}
(** A battle the walk ran into, and whether the reader listed that Pokémon in
    the 5 s before (1) or not (0). *)

type outcome = {
  battles : battle list;
  fell : string option;  (** the drop fallen over *)
  wedged_ms : float;  (** time against a rock or wall *)
  friend_ms : float;  (** time pressed against a trailing friend *)
  ended : Meadow_world.vec;
  turns : int;
  failure : string option;
  trace : Meadow_world.vec list;
  frames_wild_near : int;  (** frames with a wild Pokémon within 3 s *)
  frames_wild_near_seen : int;  (** of those, with it read *)
  false_sightings : int;  (** sightings of a friend, an item or a stray *)
  steering : Meadow_steering.t;
  ran_ms : float;  (** the walk's time, battles' fleeing left out *)
  metrics : Nav_metrics.t;
      (** trajectory smoothness, pause time, and effective velocity *)
}
(** How a run went. *)

val play :
  Meadow_world.t ->
  avoid:bool ->
  ?lag_frames:int ->
  ?noise:Meadow_noise.t ->
  ?fled_camera:bool ->
  ?reaim:bool ->
  ?curious:bool ->
  ?edges:bool ->
  ?pushed:bool ->
  ?pictures:Meadow_keyframe.picture list ->
  leg list ->
  outcome
(** The legs walked in order, a battle fled: options as {!start}'s, [reaim] by
    {!Sv_walk.Flee_reaim}, [pushed] by {!Meadow_push}, the legs' key frames read
    off [pictures] ({!Meadow_keyframe}). *)

type run = Meadow_run_state.run
(** A walk under way. *)

val start :
  Meadow_world.t ->
  avoid:bool ->
  ?lag_frames:int ->
  ?noise:Meadow_noise.t ->
  ?fled_camera:bool ->
  ?reaim:bool ->
  ?curious:bool ->
  ?edges:bool ->
  ?pushed:bool ->
  ?pictures:Meadow_keyframe.picture list ->
  unit ->
  run
(** A walk about to start, for a walk other than legs ({!Meadow_goal}). *)

val dodge_steps : run -> Sv_walk.Dodge_sticks.game_steps
(** The real dodge's steps on the simulated world. *)

val hold_probe : run -> Sv_rules.Keyframe_gate.t option -> unit
(** The key-frame probe the walk holds from now: over the gate's pictures,
    fresh; none without a gate. *)

val read_fresh :
  run -> Sv_rules.Keyframe_gate.t -> Sv_rules.Keyframe_gate.hit list option
(** Standing, the first reading of a fresh probe over the gate's pictures, as
    the walk's [read_keyframe_hits] waits for one; the probe is left held. *)

val wait : run -> float -> unit
(** Stand this many ms. *)

val turn : run -> deg:float -> unit
(** The press the walk sends to turn the camera this many degrees right,
    standing ({!Sv_rules.Camera_turn.hold_ms} at the walk's rate), as the
    world's camera answers it. *)

val camera_dead_ms : float
(** A press's first ms that turn the camera nothing. *)

val outcome : run -> string option -> outcome
(** How the walk went, with its failure if any. *)

val followed : leg -> leg list
(** The leg cut before each of its recording's camera turns, each piece
    following a landmark down its own heading ({!Meadow_follow.stretches}). *)

(** A walk's ["timed_sticks"] with ["dodge_pokemon": true]: the recorded sticks
    played back, turned off their line around the wild Pokémon in view and back
    onto it ({!Pokemon_dodge}), turned away from one that shows a "!"
    ({!Alert_escape}), and gone on with at once after a battle that starts
    anyway. GamePilot's own: the fork walks Area Zero's meadow by a trained
    object detector's landmarks. *)

(** Why a race stopped before its batch ran out. *)
type stop =
  | Battle of Timed_sticks.cut  (** The battle's action menu showed. *)
  | Turn of float  (** [turn] asked for another turn, at this daemon time. *)

type seen = Dodge_frame.seen = {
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
      (** Ground not to run on in the walking view, placed from the player. *)
  keyframe : Sv_rules.Keyframe_gate.hit list option;
      (** The key-frame probe's fits, when the walk has a ["keyframe"] end. *)
}
(** What a frame of the race shows. *)

type game_steps = {
  race :
    Wire.command list ->
    started:(float -> unit) ->
    turn:(t_ms:float -> seen -> bool) ->
    stop option;
      (** Send the batch, calling [started] with the daemon time the sticks go
          out (after the probes are set up) and [turn] with each overworld
          frame's sightings: [Some] when the battle menu showed or [turn] said
          to stop, [None] when the batch ran out. *)
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
      (** The battle on screen met as the walk's [wild] says. *)
  reaim_after_flee :
    Camera_aim.landmark -> (unit, Engine_run.Failure.cause) result;
      (** The camera turned back to the followed landmark's target after a fled
          battle ({!Flee_reaim}). *)
  reaim_keyframe :
    Sv_rules.Keyframe_steer.t ->
    turned:Sv_rules.Keyframe_steer.turned ->
    at_ms:float ->
    (unit, Engine_run.Failure.cause) result;
      (** The camera turned back onto the waypoint key frame nearest the
          recording's [at_ms] after a fled battle ({!Keyframe_reaim}). *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What a wide-gap piece reads and does in the game. *)

val play :
  game_steps ->
  ?gap:bool ->
  ?camera_steer:bool ->
  ?lanes:bool ->
  ?rim:float ->
  ?follow:Camera_aim.landmark ->
  ?arrive_x_px:int ->
  ?keyframe:Sv_rules.Keyframe_gate.t ->
  ?steer:Sv_rules.Keyframe_steer.t ->
  ?camera_yaw:Sv_rules.camera_yaw ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves turned by the gap's turn, the camera at [camera_yaw]; after a
    battle the time left, [follow] or [steer] re-aimed first. [Ok] also when a
    talk or the walk's own battle starts; [leg_interrupted] after 3 battles; a
    [keyframe] gate ends it; [steer]'s key frames keep its heading. *)

val play_reckoned :
  game_steps ->
  ?gap:bool ->
  ?camera_steer:bool ->
  ?keyframe:Sv_rules.Keyframe_gate.t ->
  ?require_keyframe:bool ->
  ?keyframe_hit:bool ref ->
  ?camera_yaw:Sv_rules.camera_yaw ->
  ?hazards:Plane_hazards.t ->
  ?goal_side:float ->
  Sv_rules.Walk_args.stick_move list ->
  ((Recorded_path.point * float) option, Engine_run.Failure.cause) result
(** {!play}, the turns keeping their room from [hazards] (in the moves' own
    frame, {!Pokemon_dodge.on_path}, until a battle) and preferring [goal_side];
    with [camera_steer], turns steer the camera via the right stick while
    holding the left stick straight forward. Returns where the walk reckons it
    ended on the moves' plane (along the first move's heading and to its right,
    seconds) and the total camera yaw delta in degrees ([None] when no batch
    ran). *)

(** A walk's ["timed_sticks"] with ["dodge_pokemon": true]: the recorded sticks
    played back, turned off their line around the wild Pokémon in view and back
    onto it ({!Pokemon_dodge}), turned away from one that shows a "!"
    ({!Alert_escape}), and gone on with at once after a battle that starts
    anyway. GamePilot's own: the fork walks Area Zero's overworld by a trained
    object detector's landmarks. *)

(** Why a race stopped before its batch ran out. *)
type stop =
  | Battle of Timed_sticks.cut  (** The battle's action menu showed. *)
  | Turn of float  (** [turn] asked for another turn, at this daemon time. *)
  | Stalled of int
      (** Confirmed visual stall after the one escape sidestep, held this many
          ms. *)

type seen = Dodge_walk.seen = {
  looked : bool;
      (** Whether the frame's picture was read for Pokémon, marks and ground; if
          not, their empty readings say nothing. *)
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
      (** The wild Pokémon in the walking camera's view. *)
  landmark : Camera_aim.sighting list;
      (** A followed landmark's placements; none when none is followed. *)
  ground : Sv_readers.Ground_ahead.t option;
      (** The ground ahead in the map-like view, when the walk reads it. *)
  marks : Sv_readers.Alert_mark.mark list;
      (** The "!" of the Pokémon that have noticed the player. *)
  doubtful : Sv_readers.Overworld_pokemon.sighting list;
      (** {!Sv_readers.Standout_pokemon.doubtful} *)
  curious : Sv_readers.Curious_mark.mark list;
      (** The "?" of the Pokémon about to come at the player. *)
  rocks : Overworld_camera.pokemon list;
      (** Ground not to run on in the walking view, placed from the player. *)
  keyframe : Sv_rules.Keyframe_gate.hit list option;
      (** The key-frame probe's fits, when the walk has a ["keyframe"] end. *)
  corridor : Sv_readers.Corridor_surface.reading option;
      (** Corridor floor coverage across left, centre and right sectors, when
          the walk reads it. *)
  walkable_ground : Sv_readers.Walkable_ground.reading option;
      (** Symmetric walkable-ground shares and wall/cliff flags for live
          centring ({!Ground_centering}). *)
  pack_width : float option;
      (** How wide the player's pack stands ({!Sv_readers.Player_pack}), when
          the walk reads it. *)
  ground_motion : Visual_stall.bands;
      (** How the ground beside the player moves ({!Wall_turn}). *)
}
(** What a frame of the race shows. *)

type game_steps = {
  race :
    Wire.command list ->
    started:(float -> unit) ->
    turn:(t_ms:float -> seen -> bool) ->
    keep:(unit -> bool) option ->
    stop option;
      (** Send the batch: [started] gets the time its sticks go out, [turn] each
          overworld frame. [Some] at a battle or when [turn] says so, [None]
          when it ran out. A [turn]'s stop on which [keep] holds lets nothing
          go: the sticks run on until the next race's take their place. *)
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
  ?planned:Planned_dodge.leg ->
  ?source:Way_source.t ->
  ?lanes:bool ->
  ?rim:float ->
  ?follow:Camera_aim.landmark ->
  ?arrive_x_px:int ->
  ?keyframe:Sv_rules.Keyframe_gate.t ->
  ?steer:Sv_rules.Keyframe_steer.t ->
  ?camera_yaw:Sv_rules.camera_yaw ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves turned by the gap's turn; after a battle the time left, [follow]
    or [steer] re-aimed first. [Ok] also when a talk or the walk's own battle
    starts, or at a [keyframe] gate. A [planned] walk with a [source] asks its
    way as it runs, until a talk. {!Dodge_failures} has the failures. *)

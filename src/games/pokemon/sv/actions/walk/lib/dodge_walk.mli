(** A wide-gap walk on timed sticks ({!Dodge_sticks}): what a frame shows, the
    walk's options, and its state between batches and within one. GamePilot's
    own. *)

type seen = {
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
      (** Ground not to run on (rock, wall, a drop's edge) in the walking view,
          placed from the player like a Pokémon's feet; none until a reader
          gives them. *)
  keyframe : Sv_rules.Keyframe_gate.hit list option;
      (** The key-frame probe's fits, one per reference, when the walk has a
          ["keyframe"] end. *)
  corridor : Sv_readers.Corridor_surface.reading option;
      (** Corridor floor coverage across left, centre and right sectors, when
          the walk reads it. *)
  walkable_ground : Sv_readers.Walkable_ground.reading option;
      (** Symmetric walkable-ground shares and wall/cliff flags for live
          centring ({!Ground_centering}). *)
  ground_motion : Visual_stall.bands;
      (** How the ground beside the player moves ({!Wall_turn}). *)
}
(** What a frame of the race shows. *)

type new_line = {
  way : Way_source.way;
  turn : float;  (** {!Stretch_start.change_of_line} *)
  dodges : bool;  (** a turn was held when it was taken *)
}
(** A new stretch of the walk's way, until its sticks start. *)

type runs_on = {
  at_ms : float;  (** the frame that asked for the next sticks *)
  into_ms : float;  (** how far into these sticks it came *)
  turned_by : float;
  moves : Sv_rules.Walk_args.stick_move list;
  onto : new_line option;  (** the next ones are of a new line *)
}
(** Sticks that run on until the next ones take their place. *)

type state = {
  gap : Pokemon_dodge.t;
  plan : Planned_dodge.t;
  alert : Alert_escape.t;
  deg : float;  (** the turn the batch is sent with *)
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
  centre : Corridor_edges.centre_state;
      (** smoothed corridor floor balance and camera yaw budget *)
  ground_center : Ground_centering.state;
      (** smoothed walkable-ground centring state ({!Ground_centering}) *)
  last_ground : Sv_readers.Walkable_ground.reading option;
      (** the last look at the ground *)
  turned_at : float;  (** when a turn or a battle last changed the sticks *)
  turned_off : bool;  (** a turn has taken it off its own way *)
  runs_on : runs_on option;
      (** the sticks before, until these start; none once they let go *)
  wall : Wall_turn.t;  (** the turn from a rock it is pressed against *)
  sent : Sent_sticks.t;  (** the batches so far, this one with them *)
  camera : Counted_tilt.t;  (** how far down the camera looks *)
}
(** A wide-gap walk between batches. *)

type setup = {
  avoid : bool;
  planned : Planned_dodge.leg option;
      (** dodge by {!Planned_dodge} on this leg, its tilt the one the walk
          begins with; none for {!Pokemon_dodge} and {!Alert_escape} at every
          picture *)
  stands : Sv_rules.Walk_args.stick_move list;
      (** a planned walk's moves that stand, played once its line has ended *)
  standing : bool;  (** it stands: nothing turns it *)
  next_way : Next_way.t option;
      (** where a planned walk asks its way as it runs; none for one that is
          given whole *)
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
  mutable plan : Planned_dodge.t;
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
  mutable centre : Corridor_edges.centre_state;
      (** updated corridor centring state across the batch's frames *)
  mutable ground_center : Ground_centering.state;
      (** updated walkable-ground centring state across the batch's frames *)
  mutable last_ground : Sv_readers.Walkable_ground.reading option;
      (** the last look at the ground *)
  mutable wall : Wall_turn.t;  (** as the state's *)
  mutable camera : Counted_tilt.t;  (** as the last picture showed it *)
}
(** What a batch's frames add up to: the walk's place off its line, the turn and
    tap the last frame asked for (toward the followed landmark, or back onto the
    waypoint key frames' heading), and whether the walk arrived: the followed
    landmark showed past [arrive_x_px], or the key-frame gate held. *)

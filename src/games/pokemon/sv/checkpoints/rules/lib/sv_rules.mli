(** SV's rules for the checkpoint engine ({!Engine_rules.GAME_RULES}). Pure, and
    each part prints itself: how a plan writes them is {!Sv_plan_format}, and
    what a run keeps {!Engine_event_snapshot.Zone_event_snapshot}; {!Sv_engine}
    applies the engine to all three. *)

module Walk_args = Walk_args
(** {!Walk_args}: a walk's legs and end. *)

module Camera_focal = Camera_focal
(** {!Camera_focal}: the walking camera's focal length. *)

module Camera_turn = Camera_turn
(** {!Camera_turn}: how far a right-stick press turns the camera. *)

module Keyframe_gate = Keyframe_gate
(** {!Keyframe_gate}: a place known by key frames, and the fits that say the
    frame is there. *)

module Keyframe_steer = Keyframe_steer
(** {!Keyframe_steer}: a walk's heading kept on waypoint key frames. *)

module Goal_route = Goal_route
(** {!Goal_route}: a walk to a point on an area's plane. *)

module Fly_route = Fly_route
(** {!Fly_route}: a fly's map region and cursor move, from its places. *)

module Barrage_step = Barrage_step
(** {!Barrage_step}: one step of a Star Barrage's Let's Go script. *)

module Move_type = Move_type
(** {!Move_type}: a move's type, as its icon shows it. *)

module Remember_move = Remember_move
(** {!Remember_move}: one move a party member remembers. *)

module Mart_order = Mart_order
(** {!Mart_order}: what a Pokémon Center's shop counter is to sell. *)

module Glide = Glide
(** {!Glide}: one glide's turn, jump, glider press and forward hold. *)

module Transfer_zone = Transfer_zone
(** {!Transfer_zone}: the box slots a team crosses through to and from HOME. *)

(** Where the player stands: a zone ({!Engine_rules.Zone_pose}). *)
module Pose :
  Engine_rules.POSE
    with type t = Engine_rules.Zone_pose.t
     and type observed = Engine_rules.Zone_pose.observed

module Action = Action
(** {!Action}: SV's actions, the game's event kinds, grouped by domain. *)

(** What an SV checkpoint promises at its end (none yet). *)
module Postconditions :
  Engine_rules.POSTCONDITIONS with type t = unit and type reads = unit

val camera_tap_rate : Camera_aim.tap_rate
(** How SV's camera answers right-stick taps, for {!Action.Align_camera}: it
    turns in whole game frames, about 70 px of a far scene each. *)

type camera_yaw = {
  standing : float;
  running : float;
  dead_ms : float;  (** a press's first ms that turn nothing *)
}
(** Degrees the camera turns for each ms the right stick is held full left or
    right, standing and while the left stick runs. *)

val camera_yaw : camera_yaw
(** SV's, {!Camera_turn.deg_per_ms} standing and running, from full circles; a
    short press's loss is {!Camera_turn.short_tap}'s. *)

val item_beam_landmark : string
(** ["item_beam"]: a landmark's [reader] that is the item beam over a Poké Ball
    on the ground ([Sv_readers.Item_beam]), its centre the beam's foot. *)

val landmark_readers : string list
(** The colour readers a plan's landmark may name in place of a template. *)

val ends_at : Action.t -> Pose.t option
(** [None]: SV actions do not declare a grid target pose. *)

val position : Postconditions.t -> Pose.t option
(** [None]: SV promises no end zone. *)

val end_place : Postconditions.t -> Postconditions.t option
(** [None]: SV checks no end-place skip signature before running events. *)

val can_change :
  Action.t Engine_rules.Event_action.t ->
  Engine_postcondition.Postcondition.result ->
  bool
(** [true]: any event may make any promise of a change. *)

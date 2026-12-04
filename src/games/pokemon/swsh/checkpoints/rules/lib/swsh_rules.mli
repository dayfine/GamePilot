(** Sword and Shield checkpoint rules. *)

module Pose = Engine_rules.Zone_pose
(** The player's zone and optional landmark. *)

(** Camera mode for a SwSh walk. *)
type walk_style =
  | Steer
      (** Fixed-camera zone (routes, towns, interiors): each leg holds a steady
          screen-relative direction. *)
  | Free_camera
      (** Free-camera zone (Wild Area, Crown Tundra): a diagonal hold orbits the
          trailing camera, so routes pair short turn legs with straight [0°]
          legs. *)

type walk = {
  legs : Engine_rules.Stick_leg.t list;
      (** Screen-relative stick holds, in route order. *)
  style : walk_style;
      (** Whether the walk runs in a fixed-camera or free-camera zone. *)
  endpoint : Engine_rules.Stick_endpoint.t option;
      (** The event required on the last leg, or [None] to finish all legs. *)
  stop_on_wall : bool;
      (** Treat a stall with confirmed free control as wall arrival instead of
          sidestepping. *)
  wait_before_ms : int;  (** Delay before confirming free control. *)
  earliest_end_ms : int;
      (** Ignore an endpoint before this much of the last leg. *)
}
(** A bounded SwSh walk. *)

(** SwSh's own checkpoint actions. *)
module Action : sig
  (** A game-specific action in a checkpoint plan. *)
  type t =
    | Walk of walk  (** Steer along timed legs to an optional endpoint. *)
    | Walk_clearing_battles of walk
        (** Steer along timed legs, clearing wild battles until the endpoint. *)
    | Mash_until_overworld of { b_after_a : bool }
        (** Mash A (and B when [b_after_a]) until X confirms free control. *)
    | Open_menu  (** Press X until the main menu opens. *)

  include Engine_rules.ACTION with type t := t
end

(** A checkpoint's promised end pose. *)
module Postconditions :
  Engine_rules.POSTCONDITIONS
    with type t = (Pose.t, unit) Engine_rules.Promises.with_position
     and type reads = unit

val ends_at : Action.t -> Pose.t option
(** Timed legs do not declare their target pose. *)

val position : Postconditions.t -> Pose.t option
(** The plan's promised end pose. *)

val end_place : Postconditions.t -> Postconditions.t option
(** No early end-place skip is defined. *)

val can_change :
  Action.t Engine_rules.Event_action.t ->
  Engine_postcondition.Postcondition.result ->
  bool
(** Treat any event as potentially changing the promised facts. *)

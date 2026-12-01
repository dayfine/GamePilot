(** Sword and Shield checkpoint rules. *)

module Pose = Engine_rules.Zone_pose
(** The player's zone and optional landmark. *)

type walk = {
  legs : Engine_rules.Stick_leg.t list;
      (** Screen-relative stick holds, in route order. *)
  endpoint : Engine_rules.Stick_endpoint.t;
      (** The event required on the last leg. *)
  wait_before_ms : int;  (** Delay before confirming free control. *)
  earliest_end_ms : int;
      (** Ignore an endpoint before this much of the last leg. *)
}
(** A bounded SwSh walk. *)

(** SwSh's own checkpoint actions. *)
module Action : sig
  (** A game-specific action in a checkpoint plan. *)
  type t = Walk of walk  (** Steer to an observed endpoint. *)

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

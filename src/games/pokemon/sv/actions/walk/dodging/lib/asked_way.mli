(** The way of a walk that asks it as it runs ({!Next_way}), in the walk's
    state. A walk that is given whole hears nothing here and wishes nothing.
    GamePilot's own. *)

open Dodge_walk

type heard = {
  due : Next_way.due;
  estimate : Sv_place.Walk_estimate.t;  (** as the source leaves it *)
  walk : state;
}
(** What an event comes to. *)

val on : Sv_place.Walk_estimate.t -> state -> Way_source.event -> heard
(** {!Next_way.on} *)

val camera :
  Sv_place.Walk_estimate.t ->
  state ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * state
(** {!Next_way.camera} *)

val camera_meanwhile :
  Sv_place.Walk_estimate.t ->
  state ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * state
(** {!Next_way.camera_meanwhile} *)

val downhill : state -> bool
(** {!Next_way.downhill}; not without a way. *)

val beside : state -> Sv_rules.Route_legs.beside
(** {!Next_way.beside}; nothing without a way. *)

val course : Sv_place.Walk_estimate.t -> state -> t_ms:float -> float option
(** {!Next_way.course} *)

val news : state -> Next_way.news list * state
(** {!Next_way.news} *)

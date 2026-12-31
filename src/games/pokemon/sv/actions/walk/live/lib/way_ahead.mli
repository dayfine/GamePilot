(** What the pictures of a walk led by its legs show of the way
    ({!Sv_ways.Way_shown}). Each race asks for every landmark of the route, and
    for what the leg the walk was on as it began is led from: its sides, or the
    grass it ends on. GamePilot's own. *)

type t
(** One walk's readers, and the newest picture they read. *)

val make :
  picture:Wire.box ->
  readers:(module Landmark_reader.S) list ->
  Sv_rules.Route_legs.t ->
  Sv_place.Walk_estimate.t ref ->
  (t, string) result
(** Of a game shown in this box of the picture; the estimate is the walk's own,
    and the {!listener} tells it how far the pictures show the camera turned.
    [Error] names a landmark that none of the readers finds, or a leg with a
    wall on the left, which nothing reads yet. *)

val newest : t -> leg:Sv_rules.Route_legs.leg -> Sv_ways.Way_shown.t option
(** The newest picture read, the same one again until the next is read; it may
    be of an earlier leg. The next race asks for [leg]. *)

val held : t -> Wire.probe_spec list
(** What the caller holds for the whole walk ({!Ground_ahead.held}); the
    listener's own probes are asked race by race. *)

val listener : t -> Sv_dodging.Frame_listener.t
(** What is to hear of the walk's races. *)

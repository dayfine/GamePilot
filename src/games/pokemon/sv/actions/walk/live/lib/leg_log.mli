(** The log of which described leg a walk is on ({!Sv_ways.Leg_progress}): a
    line as each leg begins and as the last one ends, with where the walk has
    the player then, and one as the walk ends. It goes by where the player runs
    and by whether the ground there is grass. A race that saw a landmark its leg
    is confirmed by ends with a line of its direction ({!Landmarks_ahead}). No
    stick depends on it. GamePilot's own. *)

type t
(** The log of a checkpoint's walks. *)

val make :
  picture:Wire.box ->
  readers:(module Landmark_reader.S) list ->
  log:(string -> unit) ->
  t
(** Of a game shown in this box of the picture. Landmarks that none of the
    readers finds are not looked for. *)

val following :
  t ->
  Sv_rules.Described_route.t ->
  Sv_place.Walk_estimate.t ref ->
  (unit -> 'a) ->
  'a
(** While the function runs, a walk described like this runs, and this is its
    own estimate. Without legs nothing is logged. *)

val listener : t -> Sv_dodging.Frame_listener.t
(** What is to hear of the walk's races. What a race's pictures tell is logged
    after it. *)

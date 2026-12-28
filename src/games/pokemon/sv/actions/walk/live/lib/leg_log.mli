(** The log of which described leg a walk is on ({!Sv_ways.Leg_progress}): a
    line as each leg begins and as the last one ends, with where the walk has
    the player then, and one as the walk ends. It goes by where the player runs
    and by whether the ground there is grass; it reads no landmark and no sight.
    No stick depends on it. GamePilot's own. *)

type t
(** The log of a checkpoint's walks. *)

val make : picture:Wire.box -> log:(string -> unit) -> t
(** Of a game shown in this box of the picture. *)

val following :
  t ->
  Sv_rules.Described_route.leg list ->
  Sv_place.Walk_estimate.t ref ->
  (unit -> 'a) ->
  'a
(** While the function runs, a walk told in these legs runs, and this is its own
    estimate. Without legs nothing is logged. *)

val listener : t -> Sv_dodging.Frame_listener.t
(** What is to hear of the walk's races. What a race's pictures tell is logged
    after it. *)

(** Whether the bag holds the Escape Ropes a checkpoint leaves by, checked on
    the console before its first event: a cave with no rope left has no way out
    at the end of a hunt. *)

val of_plan :
  options:Run_options.t -> Pokemon_engine.Plan.t -> (int, string) result
(** The ropes the bag must hold at the start: those the plan uses less those it
    buys or picks up first; 0 for a plan that uses none. *)

val judge : needed:int -> int option -> (unit, string) result
(** [Error] when the count read is below [needed]; a count that did not read
    ([None]) passes, so a misread never blocks a run. *)

val check :
  log:(string -> unit) ->
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  (unit, string) result
(** Opens the bag and judges it, only for a plan that needs a rope. In the
    effect context, with the menus closed before and after. *)

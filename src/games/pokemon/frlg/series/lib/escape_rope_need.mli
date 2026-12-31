(** Whether the bag holds the Escape Ropes that the way back outdoors takes,
    checked on the console before a checkpoint's first event: a hunt deep in a
    cave ends in one checkpoint and leaves by rope in a later one. *)

val until_free :
  Frlg_overworld.Frlg_steps.world ->
  ?route:string ->
  options:Run_options.t ->
  plan_dir:string ->
  string ->
  (int, string) result
(** The ropes the bag must hold at the checkpoint's start: those used by it and
    by the ones after it in its folder, up to the first that starts outdoors or
    in a Pokemon Center, less those bought or picked up before each use. *)

val judge : needed:int -> int option -> (unit, string) result
(** [Error] when the count read is below [needed]; a count that did not read
    ([None]) passes, so a misread never blocks a run. *)

val check : log:(string -> unit) -> int -> (unit, string) result
(** Opens the bag and judges it, only when a rope is needed. In the effect
    context, with the menus closed before and after. *)

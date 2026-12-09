(** After a hold onto a warp: its fade, a map preview's fades if one shows, the
    fade-in and the step out of a doorway, until the player takes input; a
    failure is a value. Ported from the fork's
    Overworld/PokemonFRLG_OverworldWalk. *)

val warp_fade_timeout_ms : int
(** 3000: after a hold onto a warp, how long its fade may take to show. *)

val fade_up_timeout_ms : int
(** 5000: how long a warp's fade may take to come back up, and then how long the
    screen may take to stand still in full light (past that the walk goes on).
*)

val door_step_out_ms : int
(** 1000: from a warp's fade coming up, how long the game takes to walk the
    player out of a doorway, ignoring presses. *)

val faded : Effects.measurements -> bool
(** The screen is in a fade ({!Frlg_readers.Screen_facts}). *)

val wait_out :
  log:(string -> unit) ->
  Grid_walker.Watch_along.t ->
  preview:bool ->
  steps_out:bool ->
  (unit, Pokemon_engine.Failure.cause) result
(** Waits the warp out, its fade watched along the hold by the watch. Fails as
    [no_warp_fade] or [fade_stuck]. *)

val wait_out_or_hold_again :
  log:(string -> unit) ->
  hold_again:(unit -> Grid_walker.Watch_along.t) ->
  Grid_walker.Watch_along.t ->
  preview:bool ->
  steps_out:bool ->
  (unit, Pokemon_engine.Failure.cause) result
(** {!wait_out}; with no fade (a hold after a battle may only turn the player)
    the leg held again ([hold_again]) and the warp waited out once more. The
    fork instead taps into the warp a step at a time, up to twice. *)

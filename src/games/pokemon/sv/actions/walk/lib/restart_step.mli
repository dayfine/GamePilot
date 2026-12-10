(** A waypoint's walk that restarts, after an arrival read elsewhere, no closer
    to the pin than its last restart is pressed on something the minimap could
    not show (it gave no read): it steps aside ({!Sidestep}) before walking on.

    Ours, not a port: the fork's AutoStory walks never read the player's map
    position. *)

val step_aside :
  Sidestep.game_steps ->
  watch:Stall_watch.t ->
  from:Stick_walk.Map_leg.point ->
  pin:Stick_walk.Map_leg.point ->
  correction:int ->
  (unit, Engine_run.Failure.cause) result
(** Notes the restart from the read [from] ({!Stall_watch.restart}); when it is
    no closer to [pin] than the last one, a {!Sidestep.step} off the line to
    [pin]. *)

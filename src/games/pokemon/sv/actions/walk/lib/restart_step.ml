(* A waypoint restarted from a read where the last restart began: the holds
   between moved the player nowhere (a signboard by Medali's Gym, Violet 08.05,
   with no minimap read to show the hold stopped short). *)
let step_aside (steps : Sidestep.game_steps) ~watch
    ~(from : Stick_walk.Map_leg.point) ~pin ~correction =
  if Stall_watch.restart watch from then (
    steps.log
      "the walk restarts where it last restarted: something is in the way.";
    Sidestep.step steps ~heading:(Sidestep.heading_to from pin) ~correction)
  else Ok ()

(* The walk begins again no nearer the pin than last time: something the
   minimap could not show is in the way. *)
let step_aside (steps : Sidestep.game_steps) ~watch
    ~(from : Stick_walk.Map_leg.point) ~pin ~correction =
  if Stall_watch.restart watch ~pin from then (
    steps.log
      "the walk restarts no closer than it last restarted: something is in the \
       way.";
    Sidestep.step steps
      ~heading:(Stick_walk.Map_leg.bearing from pin)
      ~correction)
  else Ok ()

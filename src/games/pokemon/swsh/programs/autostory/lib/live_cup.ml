let spin_steps ~log : Cup_spin.game_steps =
  { submit = (fun cmds -> ignore (Effects.submit cmds)); log }

let ride_steps ~log mash : Cup_ride.game_steps =
  {
    spin = Cup_spin.run (spin_steps ~log);
    control_free = (fun () -> Mash_control.control_free mash);
    now = Effects.now;
    log;
  }

let actions ~log mash =
  [
    (Cup_spin.action_name, Cup_spin.action (spin_steps ~log));
    (Cup_ride.action_name, Cup_ride.action (ride_steps ~log mash));
  ]

let spin_steps ~log : Cup_spin.game_steps =
  { submit = (fun cmds -> ignore (Effects.submit cmds)); log }

let ride_steps ~log mash : Cup_ride.game_steps =
  {
    spin = Cup_spin.run (spin_steps ~log);
    control_free = (fun () -> Mash_control.control_free mash);
    in_right_lane =
      (fun () ->
        Option.fold ~none:false ~some:Swsh_readers.Cup_lane.in_right_lane
          (Effects.read ()));
    now = Effects.now;
    log;
  }

let ride ~picture ~log mash event args =
  Effects.with_probes (Swsh_readers.Cup_lane.probes ~picture) (fun () ->
      Cup_ride.action (ride_steps ~log mash) event args)

let actions ~picture ~log mash =
  [
    (Cup_spin.action_name, Cup_spin.action (spin_steps ~log));
    (Cup_ride.action_name, ride ~picture ~log mash);
  ]

open Sv_readers

let seen m : Dodge_sticks.seen =
  {
    pokemon = Overworld_pokemon.sightings m;
    marks = Alert_mark.marks m;
    curious = Curious_mark.marks m;
    walkable_ground = Some (Walkable_ground.read m);
    landmark = [];
    ground = None;
    rocks = [];
    keyframe = None;
    corridor = None;
  }

let probes ~picture =
  Battle_menu.probes ~picture
  @ Overworld_pokemon.probes ~picture
  @ Alert_mark.probes ~picture
  @ Curious_mark.probes ~picture
  @ Walkable_ground.probes ~picture

let race ~picture ~screen_of cs ~started ~stop =
  let stop_at (m : Effects.measurements) =
    stop
      ({ screen = screen_of m; t_ms = m.t_ms; battle_slot = Battle_menu.read m }
        : Walk_and_talk_steps.raced_frame)
      (seen m)
  in
  Effects.with_probes (probes ~picture) (fun () ->
      started (Effects.now ());
      match Effects.race cs ~stop:stop_at with
      | Effects.Stopped _ -> true
      | Effects.Finished _ -> false)

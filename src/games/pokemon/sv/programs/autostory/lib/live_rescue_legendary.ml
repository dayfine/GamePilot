open Sv_readers

let screen_of m : Rescue_legendary.screen =
  {
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    bag = Bag_menu.read m;
    battle_slot = Battle_menu.read m;
  }

let read_screen () =
  Option.fold ~none:Rescue_legendary.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture =
  Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ Bag_menu.probes ~picture
  @ Battle_menu.probes ~picture

let run ~picture ~log () =
  let steps : Rescue_legendary.game_steps =
    {
      read_screen;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      race =
        (fun cs ~stop ->
          match Effects.race cs ~stop:(fun m -> stop (screen_of m)) with
          | Effects.Stopped _ -> true
          | Effects.Finished _ -> false);
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (probes ~picture) (fun () -> Rescue_legendary.run steps)

open Sv_readers

let screen_of m : Pick_starter.screen =
  {
    main_menu = Main_menu.cursor m;
    menu_lit = Menu_highlight.shown m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    map = Map_screen.read m;
    north = Radar_north.read m;
    tutorial = Tutorial_card.shown m;
  }

let read_screen () =
  Option.fold ~none:Pick_starter.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture (t : Sv_walk_live.Live_overworld.templates) =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ Map_screen.probes ~picture
      ~exit:(Effects.upload_template t.exit)
      ~rotate:(Effects.upload_template t.rotate)
  @ Radar_north.probes ~picture ~template:(Effects.upload_template t.north)
  @ Tutorial_card.probes ~picture
  @ Menu_highlight.probes ~picture

let run ~picture ~log t starter =
  let steps : Pick_starter.game_steps =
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
  Effects.with_probes (probes ~picture t) (fun () ->
      Pick_starter.run steps starter)

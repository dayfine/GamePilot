open Sv_readers

let screen_of m : Walk_and_talk.screen =
  {
    menu_open = Main_menu.cursor m <> None || Menu_highlight.shown m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    map = Map_screen.read m <> Not_shown;
    bearing = Radar_north.read m;
  }

let read_screen () =
  Option.fold ~none:Walk_and_talk.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture (t : Live_overworld.templates) =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ Map_screen.probes ~picture
      ~exit:(Effects.upload_template t.exit)
      ~rotate:(Effects.upload_template t.rotate)
  @ Radar_north.probes ~picture ~template:(Effects.upload_template t.north)
  @ Menu_highlight.probes ~picture

let run ~picture ~log t route =
  let steps : Walk_and_talk.game_steps =
    {
      read_screen;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (probes ~picture t) (fun () ->
      Walk_and_talk.run steps route)

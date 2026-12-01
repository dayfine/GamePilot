open Sv_readers

let screen_of m : Walk_and_talk.screen =
  {
    menu_open = Main_menu.cursor m <> None || Menu_highlight.shown m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    map = Map_screen.read m <> Not_shown;
    north = Radar_north.read m;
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

let holding_probes ~picture t f = Effects.with_probes (probes ~picture t) f

let run ~picture ~log t play =
  let steps : Walk_and_talk.game_steps =
    {
      read_screen;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      now = Effects.now;
      log;
    }
  in
  holding_probes ~picture t (fun () -> play steps)

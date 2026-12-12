open Sv_readers

let screen_of m : Tutorial_save.screen =
  {
    menu_open = Main_menu.cursor m <> None || Menu_highlight.shown m;
    overworld = Overworld.shown m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
  }

let nothing : Tutorial_save.screen =
  {
    menu_open = false;
    overworld = false;
    yes_no = Not_shown;
    dialog = No_dialog;
  }

let read_screen () =
  Option.fold ~none:nothing ~some:screen_of (Switch.Fresh_frame.read ())

let probes ~picture =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture
  @ Menu_highlight.probes ~picture
  @ Overworld.probes ~picture

let run ~picture ~log () =
  let steps : Tutorial_save.game_steps =
    {
      read_screen;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (probes ~picture) (fun () ->
      Tutorial_save.run_to_overworld steps)

open Swsh_readers

let read_screen () : Menu_control.screen =
  match Switch.Fresh_frame.read () with
  | None -> { main_menu = false; save_screen = Not_shown; y_comm_icon = false }
  | Some m ->
      {
        main_menu = Main_menu.shown m;
        save_screen = Save_screen.read m;
        y_comm_icon = Y_comm_icon.shown m;
      }

let game_steps ~log : Menu_control.game_steps =
  {
    read_screen;
    submit = (fun cmds -> ignore (Effects.submit cmds));
    now = Effects.now;
    log;
  }

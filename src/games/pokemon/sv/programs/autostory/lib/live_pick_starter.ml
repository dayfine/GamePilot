open Sv_readers

let ( let* ) = Result.bind

type templates = { north : string; exit : string; rotate : string }

let read = Repo_io.Repo_files.read_bytes

let read_templates () =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read Map_screen.rotate_template in
  Ok { north; exit; rotate }

let fresh_frame_ms = 500

let fresh () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:fresh_frame_ms (fun (m : Effects.measurements) ->
        m.t_ms > t0)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

let screen_of m : Pick_starter.screen =
  {
    main_menu = Main_menu.cursor m;
    menu_lit = Menu_highlight.shown m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    map = Map_screen.read m <> Not_shown;
    bearing = Radar_north.read m;
    tutorial = Tutorial_card.shown m;
  }

let read_screen () =
  Option.fold ~none:Pick_starter.nothing ~some:screen_of (fresh ())

let probes ~picture t =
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
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (probes ~picture t) (fun () ->
      Pick_starter.run steps starter)

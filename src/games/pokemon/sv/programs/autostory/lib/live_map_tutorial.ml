open Sv_readers

let ( let* ) = Result.bind

type templates = { exit : string; rotate : string; white_a : string }

let read = Repo_io.Repo_files.read_bytes

let read_templates ~language =
  let* exit = read Map_screen.exit_template in
  let* rotate = read (Map_screen.rotate_template ~language) in
  let* white_a = read White_a_button.template in
  Ok { exit; rotate; white_a }

let screen_of m : Map_tutorial.screen =
  {
    main_menu = Main_menu.cursor m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    white_a = White_a_button.shown m;
    map = Map_screen.read m;
  }

let read_screen () =
  Option.fold ~none:Map_tutorial.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture t =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ White_a_button.probes ~picture ~template:(Effects.upload_template t.white_a)
  @ Map_screen.probes ~picture
      ~exit:(Effects.upload_template t.exit)
      ~rotate:(Effects.upload_template t.rotate)

let run ~picture ~log t =
  let steps : Map_tutorial.game_steps =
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
  Effects.with_probes (probes ~picture t) (fun () -> Map_tutorial.run steps)

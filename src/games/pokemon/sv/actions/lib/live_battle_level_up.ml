open Sv_readers

let screen_of m : Battle_level_up_steps.screen =
  {
    scene = Evolution_scene.read m;
    dialog = Dialog_box.read m;
    yes_no = Yes_no.read m <> Yes_no.Not_shown;
  }

let nothing : Battle_level_up_steps.screen =
  { scene = Not_shown; dialog = No_dialog; yes_no = false }

let read_screen ~picture () =
  let probes =
    Evolution_scene.probes ~picture
    @ Dialog_box.probes ~picture @ Yes_no.probes ~picture
  in
  Effects.with_probes probes (fun () ->
      Option.fold ~none:nothing ~some:screen_of (Battle_press.read_frame ()))

let game_steps ~picture ~log =
  Battle_level_up_steps.make ~read_screen:(read_screen ~picture)
    ~submit:Battle_press.submit ~now:Effects.now ~log

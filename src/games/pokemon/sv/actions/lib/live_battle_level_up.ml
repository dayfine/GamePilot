open Sv_readers

let forget_cursor m =
  match Move_list.read m with
  | Some { kind = Forget_list; cursor; _ } -> Some cursor
  | Some { kind = Remember_list; _ } | None -> None

let screen_of m : Battle_level_up_steps.screen =
  {
    scene = Evolution_scene.read m;
    dialog = Dialog_box.read m;
    yes_no = Yes_no.read m <> Yes_no.Not_shown;
    choice = Move_learn_choice.read m;
    forget_cursor = forget_cursor m;
  }

let nothing : Battle_level_up_steps.screen =
  {
    scene = Not_shown;
    dialog = No_dialog;
    yes_no = false;
    choice = Not_shown;
    forget_cursor = None;
  }

let read_screen ~picture () =
  let probes =
    Evolution_scene.probes ~picture
    @ Dialog_box.probes ~picture @ Yes_no.probes ~picture
    @ Move_learn_choice.probes ~picture
    @ Move_list.probes ~picture
  in
  Effects.with_probes probes (fun () ->
      Option.fold ~none:nothing ~some:screen_of (Battle_press.read_frame ()))

let game_steps ~picture ~log =
  Battle_level_up_steps.make ~read_screen:(read_screen ~picture)
    ~submit:Battle_press.submit ~now:Effects.now ~log

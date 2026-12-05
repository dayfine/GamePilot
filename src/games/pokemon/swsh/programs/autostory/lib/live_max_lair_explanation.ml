open Swsh_readers

let ( let* ) = Result.bind
let assets = "src/games/pokemon/swsh/assets/max-lair-"

let load label =
  match Repo_io.Repo_files.read_bytes (assets ^ label ^ ".png") with
  | Ok bytes -> Ok (Effects.upload_template bytes)
  | Error msg ->
      Error
        (Engine_run.Failure.cause ~repeats:true "missing_max_lair_template" msg)

let templates () =
  let* question = load "explanation-question" in
  let* advance_arrow = load "dialog-advance" in
  let* yes_selected = load "explanation-yes" in
  let* objective = load "adventure-objective" in
  Ok { Max_lair_scene.question; advance_arrow; yes_selected; objective }

let read_screen () : Max_lair_explanation.screen =
  let frame = Switch.Fresh_frame.read () in
  let seen read = Option.fold ~none:false ~some:read frame in
  {
    explanation_question = seen Max_lair_scene.explanation_question;
    advance_arrow = seen Max_lair_scene.advance_arrow;
    yes_selected = seen Max_lair_scene.yes_selected;
    dialog = seen (fun m -> Dialog_box.read m <> No_dialog);
    main_menu = seen Main_menu.shown;
    adventure_objective = seen Max_lair_scene.adventure_objective;
  }

let run ~picture ~menu_steps =
  let* templates = templates () in
  let steps : Max_lair_explanation.game_steps =
    {
      read_screen;
      submit = (fun cmds -> ignore (Effects.submit cmds));
      now = Effects.now;
      close_menu = (fun () -> Menu_control.close_menu menu_steps);
    }
  in
  Effects.with_probes (Max_lair_scene.probes ~picture templates) (fun () ->
      Max_lair_explanation.run steps)

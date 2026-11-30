module Series = Bdsp_checkpoint_series.Checkpoint_series

let ( let* ) = Result.bind

(* Each icon template's bytes, read from the repo. *)
let read_icons assets =
  List.fold_right
    (fun (name, path) acc ->
      let* icons = acc in
      let* png = Repo_io.Repo_files.read_bytes path in
      Ok ((name, png) :: icons))
    assets (Ok [])

(* Every medicine's and every ball's icon template. *)
let icon_templates () =
  let* medicines = read_icons Bdsp_readers.Medicine_list.icon_assets in
  let* balls = read_icons Bdsp_readers.Ball_carousel.icon_assets in
  Ok (medicines, balls)

let catch ~log ~picture ~options (medicine_icons, ball_icons) =
  let passed, line =
    Bdsp_battle_catch.Battle_catch.run ~picture ~medicine_icons ~ball_icons
      ~options ()
  in
  log line;
  if passed then Ok ()
  else Error (Engine_run.Failure.cause ~repeats:true "battle_catch_paused" line)

let run_battle_catch ~log ~picture ~options () =
  match icon_templates () with
  | Error e ->
      Error
        (Engine_run.Failure.cause ~repeats:false "icons_missing"
           ("bdsp.battle_catch: icons: " ^ e))
  | Ok icons -> catch ~log ~picture ~options icons

let run_action ~log ~picture ~options = function
  | Bdsp_rules.Action.Save_game -> Series.run_save_game ~log ~picture ()
  | Bdsp_rules.Action.Battle_catch -> run_battle_catch ~log ~picture ~options ()
  | _ ->
      Error
        (Engine_run.Failure.cause ~repeats:true "unexpected_action"
           "bdsp.battle_catch does not handle this action")

let run_series ~program ~options ~viewport plan_dir flags =
  Series.run_series
    (Series.default_program ~run_action)
    ~program_fields:program ~options ~viewport plan_dir flags

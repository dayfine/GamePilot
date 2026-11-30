module Series = Bdsp_checkpoint_series.Checkpoint_series
module CR = Pokemon_catch.Catch_runner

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

let catch_result ~log = function
  | Ok (CR.Caught _, line) ->
      log line;
      Ok ()
  | Ok (CR.Foe_fainted _, line) ->
      log line;
      Error (Engine_run.Failure.cause ~repeats:true "foe_fainted" line)
  | Ok (_, line) | Error line ->
      log line;
      Error (Engine_run.Failure.cause ~repeats:true "battle_catch_paused" line)

let catch ~log ~picture ~options (medicine_icons, ball_icons) =
  Bdsp_battle_catch.Battle_catch.run_outcome ~picture ~medicine_icons
    ~ball_icons ~options ()
  |> catch_result ~log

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

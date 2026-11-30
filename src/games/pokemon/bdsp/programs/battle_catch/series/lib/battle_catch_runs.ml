module Series = Bdsp_checkpoint_series.Checkpoint_series

let ( let* ) = Result.bind

(* Every medicine icon template's bytes, read from the repo. *)
let medicine_icons () =
  List.fold_right
    (fun (name, path) acc ->
      let* icons = acc in
      let* png = Repo_io.Repo_files.read_bytes path in
      Ok ((name, png) :: icons))
    Bdsp_readers.Medicine_list.icon_assets (Ok [])

let catch ~log ~picture ~options medicine_icons =
  let passed, line =
    Bdsp_battle_catch.Battle_catch.run ~picture ~medicine_icons ~options ()
  in
  log line;
  if passed then Ok ()
  else Error (Engine_run.Failure.cause ~repeats:true "battle_catch_paused" line)

let run_battle_catch ~log ~picture ~options () =
  match medicine_icons () with
  | Error e ->
      Error
        (Engine_run.Failure.cause ~repeats:false "medicine_icons_missing"
           ("bdsp.battle_catch: medicine icons: " ^ e))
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

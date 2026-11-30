open Sv_readers

let ( let* ) = Result.bind

module Names = Map.Make (String)

type templates = { rows : string Names.t; values : string Names.t }

let read_all path names =
  List.fold_left
    (fun acc name ->
      let* m = acc in
      let* bytes = Repo_io.Repo_files.read_bytes (path name) in
      Ok (Names.add name bytes m))
    (Ok Names.empty) names

let set_rows =
  List.filter_map
    (function
      | Change_settings.Set { row; value } -> Some (row, value) | Pass _ -> None)
    Change_settings.settings

let read_templates () =
  let* rows = read_all Options_menu.row_template (List.map fst set_rows) in
  let* values =
    read_all Options_menu.value_template
      (List.sort_uniq compare (List.map snd set_rows))
  in
  Ok { rows; values }

let fresh_frame_ms = 500

let fresh () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:fresh_frame_ms (fun (m : Effects.measurements) ->
        m.t_ms > t0)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

let screen_of m : Change_settings.screen =
  {
    main_menu = Main_menu.cursor m;
    options = Options_menu.shown m;
    on_row = Options_menu.on_row m;
    value_set = Options_menu.value_set m;
    yes = Yes_no.yes_highlighted m;
    dialog = Dialog_box.read m;
  }

let read_screen () =
  Option.fold ~none:Change_settings.nothing ~some:screen_of (fresh ())

let missing what = Error (Engine_run.Failure.cause ~repeats:true "assets" what)

let with_target ~picture hashes ~row ~value f =
  match Names.find_opt row hashes.rows with
  | None -> missing ("no Options template for " ^ row)
  | Some row ->
      let value = Option.bind value (fun v -> Names.find_opt v hashes.values) in
      Effects.with_probes (Options_menu.target_probes ~picture ~row ~value) f

let probes ~picture =
  Main_menu.probes ~picture
  @ Options_menu.screen_probes ~picture
  @ Yes_no.probes ~picture @ Dialog_box.probes ~picture

let run ~picture ~log t =
  let hashes =
    {
      rows = Names.map Effects.upload_template t.rows;
      values = Names.map Effects.upload_template t.values;
    }
  in
  let steps : Change_settings.game_steps =
    {
      read_screen;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      with_target = with_target ~picture hashes;
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes (probes ~picture) (fun () -> Change_settings.run steps)

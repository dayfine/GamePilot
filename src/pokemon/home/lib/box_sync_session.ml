module B = Box_view

let ( let* ) = Result.bind
let page_button = function Box_sync.Prev_box -> Wire.L | Next_box -> Wire.R

let live_game_steps ~log ~picture : Box_sync.game_steps =
  {
    ensure_multi_select = Box_pane.ensure_multi_select ~log;
    goto_home_box = Box_pane.goto_home_box;
    expect_home_box = Box_pane.expect_home_box;
    expect_pane_empty = Box_pane.expect B.pane_empty;
    expect_pane_occupied = Box_pane.expect B.pane_occupied;
    read_pane = Box_pane.read;
    find_cursor = Box_pane.find_cursor;
    walk = Box_pane.walk;
    expect_cursor = Box_pane.expect_cursor;
    move_cursor_right_pane = Box_pane.to_game_pane;
    move_cursor_left_pane = Box_pane.to_home_pane;
    shift_box = (fun dir n -> Box_pane.page (page_button dir) n);
    select_full_box = Box_pane.select_full_box;
    drop_box = Box_pane.drop_box;
    await_drop = Box_pane.await_drop;
    dismiss_message = Home_message.dismiss;
    save = (fun () -> Home_bank.save ~log);
    reopen_game = (fun () -> Home_launch.open_game_from_menu ~log);
    close =
      (fun () ->
        log "Closing Pokémon HOME.";
        Switch.Game_entry.close_game ~log ~picture Home_tile.tile_color);
    partial = Partial_box_steps.make ~log;
    log;
  }

let launch_and_sync ~log ~picture ~after_deposit (t : Home_bank.templates)
    box_templates cfgs =
  let game_icon = Effects.upload_template t.game_icon in
  let marks = Home_bank.sync_probes t in
  let run_with_menus () =
    Effects.with_probes (Home_menus.probes ~game_icon) (fun () ->
        Box_sync.run_ranges ~after_deposit (live_game_steps ~log ~picture) cfgs)
  in
  Effects.with_probes
    (B.probes box_templates @ Box_pane.cursor_probes @ marks)
    (fun () ->
      let* () =
        Home_launch.to_boxes ~log ~picture ~home_art:t.home_art
          ~home_title:t.home_title ~game_icon
      in
      run_with_menus ())

let run ~log ~picture ~after_deposit (t : Home_bank.templates) cfgs =
  if not (Switch.Picture_box.native picture) then Error Home_bank.not_native
  else
    let* () = Box_sync.validate_run after_deposit cfgs in
    let box_templates = Home_bank.upload t in
    if not (B.complete box_templates) then Error Home_bank.no_digits
    else launch_and_sync ~log ~picture ~after_deposit t box_templates cfgs

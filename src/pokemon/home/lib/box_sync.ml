module T = Switch.Timed_press
module B = Box_view
module M = Home_menus

let ( let* ) = Result.bind

type config = { home_start : int; box_count : int; game_boxes : int }
type box_step = Prev_box | Next_box
type fill = Box_pane.fill = Empty | Holds_pokemon

type game_steps = {
  ensure_multi_select : unit -> (unit, string) result;
  goto_home_box : int -> (unit, string) result;
  expect_home_box : int -> (unit, string) result;
  expect_pane_empty : B.pane -> string -> (unit, string) result;
  expect_pane_occupied : B.pane -> string -> (unit, string) result;
  read_pane : B.pane -> (fill, string) result;
  find_cursor : B.pane -> (B.slot, string) result;
  walk : Wire.button list -> unit;
  expect_cursor : B.slot -> (unit, string) result;
  move_cursor_right_pane : unit -> unit;
  move_cursor_left_pane : unit -> unit;
  shift_box : box_step -> int -> unit;
  select_full_box : Cursor_route.corner -> unit;
  drop_box : unit -> unit;
  await_drop : B.pane -> bool;
  dismiss_message : unit -> bool;
  save : unit -> (unit, string) result;
  reopen_game : unit -> (unit, string) result;
  close : unit -> (unit, string) result;
  partial : Partial_box.game_steps;
  log : string -> unit;
}

let validate_config cfg =
  if cfg.game_boxes < 1 then Error "game_boxes must be at least 1"
  else if cfg.home_start < 1 || cfg.home_start > Box_pane.home_boxes then
    Error
      (Printf.sprintf "home_start %d is outside 1..%d" cfg.home_start
         Box_pane.home_boxes)
  else if cfg.box_count < 1 || cfg.box_count > cfg.game_boxes then
    Error
      (Printf.sprintf "box_count %d is outside 1..%d" cfg.box_count
         cfg.game_boxes)
  else if cfg.home_start + cfg.box_count - 1 > Box_pane.home_boxes then
    Error
      (Printf.sprintf "HOME boxes %d..%d exceed %d" cfg.home_start
         (cfg.home_start + cfg.box_count - 1)
         Box_pane.home_boxes)
  else Ok ()

let shortest_delta = Box_pane.shortest_delta
let unsaved = "; Pokémon HOME left open, unsaved"

(* After a drop from [from]: HOME's "?" warning dims the boxes until A answers
   it. *)
let settle_drop steps ~from what =
  if steps.await_drop from then
    Home_message.accept
      { dismiss = steps.dismiss_message; log = steps.log }
      ~what
  else Ok ()

(* From the cursor's slot on [from] to [pane]'s nearer top corner: after a drop
   HOME leaves the cursor on the group's first Pokémon, and a selection started
   there misses the columns and rows before it. *)
let walk_to_corner steps ~from ~pane =
  let* at = steps.find_cursor from in
  let route = Cursor_route.plan ~from:at ~pane in
  steps.walk route.route;
  let* () = steps.expect_cursor (Cursor_route.corner_slot pane route.corner) in
  Ok route.corner

(* Pages the game's box while the cursor is on it, reads it, walks to a corner
   of HOME's box, pages that and reads it. *)
let deposit_fills steps cfg i =
  if i = 0 then steps.move_cursor_right_pane ();
  steps.shift_box Prev_box 1;
  let* game = steps.read_pane Game_box in
  let* corner = walk_to_corner steps ~from:Game_box ~pane:Home_box in
  if i > 0 then steps.shift_box Next_box 1;
  let* () = steps.expect_home_box (cfg.home_start + i) in
  let* home = steps.read_pane Home_box in
  Ok (game, home, corner)

let move_whole_box steps ~home_box ~game_box corner =
  steps.select_full_box corner;
  steps.move_cursor_right_pane ();
  steps.drop_box ();
  let* () =
    settle_drop steps ~from:Home_box
      (Printf.sprintf "the deposit of HOME %d into game box %d" home_box
         game_box)
  in
  let* () =
    steps.expect_pane_empty Home_box
      (Printf.sprintf "HOME box %d did not empty after deposit" home_box)
  in
  steps.expect_pane_occupied Game_box
    (Printf.sprintf "game box %d did not receive Pokémon" game_box)

let move_into_game steps cfg i corner =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* marks = steps.partial.read_marks () in
  let* () =
    if marks = [] then move_whole_box steps ~home_box ~game_box corner
    else Partial_box.deposit steps.partial ~marks ~home_box ~game_box
  in
  steps.log
    (Printf.sprintf "Deposited HOME %d -> game box %d (%d/%d)." home_box
       game_box (i + 1) cfg.box_count);
  Ok ()

let both_empty ~home_box ~game_box =
  Printf.sprintf "HOME box %d and game box %d are both empty%s" home_box
    game_box unsaved

let both_hold ~home_box ~game_box =
  Printf.sprintf
    "game box %d is not empty before deposit and HOME box %d holds Pokémon \
     too%s"
    game_box home_box unsaved

let skip_deposited steps cfg i =
  let* _ = walk_to_corner steps ~from:Home_box ~pane:Game_box in
  steps.log
    (Printf.sprintf
       "HOME %d has nothing left to move and game box %d holds Pokémon: \
        already deposited (%d/%d)."
       (cfg.home_start + i) (cfg.game_boxes - i) (i + 1) cfg.box_count);
  Ok 0

(* The number of boxes moved: 1, or 0 for a pair a run before deposited (HOME's
   box empty or holding only marked Pokémon, the game's holding). Otherwise both
   empty or both holding (a box half returned among them) is an error. *)
let deposit_one steps cfg i =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* game, home, corner = deposit_fills steps cfg i in
  match (game, home) with
  | Empty, Holds_pokemon ->
      Result.map (fun () -> 1) (move_into_game steps cfg i corner)
  | Holds_pokemon, Empty -> skip_deposited steps cfg i
  | Empty, Empty -> Error (both_empty ~home_box ~game_box)
  | Holds_pokemon, Holds_pokemon ->
      let* partly = Partial_box.deposited steps.partial in
      if partly then skip_deposited steps cfg i
      else Error (both_hold ~home_box ~game_box)

(* The first return starts on the game's box; a later one pages HOME's box
   while the cursor is on it after the drop, walks to a corner of the game's
   box and pages that. *)
let to_return_pair steps i =
  if i = 0 then walk_to_corner steps ~from:Game_box ~pane:Game_box
  else (
    steps.shift_box Prev_box 1;
    let* corner = walk_to_corner steps ~from:Home_box ~pane:Game_box in
    steps.shift_box Next_box 1;
    Ok corner)

let return_whole_box steps ~home_box ~game_box corner =
  let* () =
    steps.expect_pane_occupied Game_box
      (Printf.sprintf "game box %d is empty before return" game_box)
  in
  steps.select_full_box corner;
  steps.move_cursor_left_pane ();
  steps.drop_box ();
  let* () =
    settle_drop steps ~from:Game_box
      (Printf.sprintf "the return of game box %d into HOME %d" game_box home_box)
  in
  let* () =
    steps.expect_pane_occupied Home_box
      (Printf.sprintf "HOME box %d did not receive returned Pokémon" home_box)
  in
  steps.expect_pane_empty Game_box
    (Printf.sprintf "game box %d did not empty after return" game_box)

let return_one steps cfg i =
  let home_last = cfg.home_start + cfg.box_count - 1 in
  let game_last = cfg.game_boxes - cfg.box_count + 1 in
  let home_box = home_last - i in
  let game_box = game_last + i in
  let* corner = to_return_pair steps i in
  let* () = steps.expect_home_box home_box in
  let* home = steps.read_pane Home_box in
  let* () =
    match home with
    | Empty -> return_whole_box steps ~home_box ~game_box corner
    | Holds_pokemon -> Partial_box.return steps.partial ~home_box ~game_box
  in
  steps.log
    (Printf.sprintf "Returned game box %d -> HOME %d (%d/%d)." game_box home_box
       (i + 1) cfg.box_count);
  Ok ()

let rec repeat_index n f i =
  if i >= n then Ok ()
  else
    let* () = f i in
    repeat_index n f (i + 1)

let rec sum_index n f i acc =
  if i >= n then Ok acc
  else
    let* k = f i in
    sum_index n f (i + 1) (acc + k)

let deposit_pass steps cfg =
  let* () = steps.ensure_multi_select () in
  let* () = steps.goto_home_box cfg.home_start in
  sum_index cfg.box_count (deposit_one steps cfg) 0 0

(* After a reopen: HOME's last box, the game's box 1 paged back to its last. *)
let return_from_menu steps cfg =
  let home_last = cfg.home_start + cfg.box_count - 1 in
  let* () = steps.ensure_multi_select () in
  let* () = steps.goto_home_box home_last in
  steps.move_cursor_right_pane ();
  steps.shift_box Prev_box cfg.box_count;
  Ok ()

(* Nothing deposited leaves the boxes as the last pair's skip did: HOME's last
   box, the cursor on the game's last box. *)
let save_and_reopen steps cfg ~deposited =
  if deposited = 0 then (
    steps.log
      "Nothing deposited: every game box holds its HOME box already; returning \
       without saving first.";
    Ok ())
  else
    let* () = steps.save () in
    let* () = steps.reopen_game () in
    return_from_menu steps cfg

let run_sync steps cfg =
  let* () = validate_config cfg in
  let* deposited = deposit_pass steps cfg in
  let* () = save_and_reopen steps cfg ~deposited in
  let* () = repeat_index cfg.box_count (return_one steps cfg) 0 in
  let* () = steps.save () in
  steps.close ()

(* Live console steps. *)
let page_button = function Prev_box -> Wire.L | Next_box -> Wire.R

let live_game_steps ~log ~picture : game_steps =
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
    dismiss_message = (Home_message.live_game_steps ~log).dismiss;
    save = (fun () -> Home_bank.save ~log);
    reopen_game = (fun () -> Home_launch.open_game_from_menu ~log);
    close =
      (fun () ->
        log "Closing Pokémon HOME.";
        Switch.Game_entry.close_game ~log ~picture Home_tile.tile_color);
    partial = Partial_box.live_game_steps ~log;
    log;
  }

let launch_and_sync ~log ~picture (t : Home_bank.templates) box_templates cfg =
  let game_icon = Effects.upload_template t.game_icon in
  let marks = No_entry_mark.probes (Effects.upload_template t.no_entry_mark) in
  let run_with_menus () =
    Effects.with_probes (M.probes ~game_icon) (fun () ->
        run_sync (live_game_steps ~log ~picture) cfg)
  in
  Effects.with_probes
    (B.probes box_templates @ Box_pane.cursor_probes @ marks)
    (fun () ->
      let* () =
        Home_launch.to_boxes ~log ~picture ~home_art:t.home_art
          ~home_title:t.home_title ~game_icon
      in
      run_with_menus ())

let run ~log ~picture (t : Home_bank.templates) cfg =
  if not (Switch.Picture_box.native picture) then Error Home_bank.not_native
  else
    let* () = validate_config cfg in
    let box_templates = Home_bank.upload t in
    if not (B.complete box_templates) then Error Home_bank.no_digits
    else launch_and_sync ~log ~picture t box_templates cfg

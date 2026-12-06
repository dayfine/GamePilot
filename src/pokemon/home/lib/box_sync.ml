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
  cursor_to_first : B.pane -> (unit, string) result;
  move_cursor_right_pane : unit -> unit;
  move_cursor_left_pane : unit -> unit;
  shift_box : box_step -> int -> unit;
  pickup_full_box : unit -> unit;
  drop_box : unit -> unit;
  save : unit -> (unit, string) result;
  reopen_game : unit -> (unit, string) result;
  close : unit -> (unit, string) result;
  log : string -> unit;
}

let home_box_total = 300
let half_ring = home_box_total / 2

let validate_config cfg =
  if cfg.game_boxes < 1 then Error "game_boxes must be at least 1"
  else if cfg.home_start < 1 || cfg.home_start > home_box_total then
    Error
      (Printf.sprintf "home_start %d is outside 1..%d" cfg.home_start
         home_box_total)
  else if cfg.box_count < 1 || cfg.box_count > cfg.game_boxes then
    Error
      (Printf.sprintf "box_count %d is outside 1..%d" cfg.box_count
         cfg.game_boxes)
  else if cfg.home_start + cfg.box_count - 1 > home_box_total then
    Error
      (Printf.sprintf "HOME boxes %d..%d exceed %d" cfg.home_start
         (cfg.home_start + cfg.box_count - 1)
         home_box_total)
  else Ok ()

let shortest_delta ~current ~target =
  let raw = (target - current) mod home_box_total in
  let pos = if raw < 0 then raw + home_box_total else raw in
  if pos > half_ring then pos - home_box_total else pos

let unsaved = "; Pokémon HOME left open, unsaved"

(* Pages to the [i]th box pair, reads the game's box then HOME's, and leaves
   the cursor on HOME's pane. *)
let deposit_fills steps cfg i =
  if i = 0 then steps.move_cursor_right_pane ();
  steps.shift_box Prev_box 1;
  let* game = steps.read_pane Game_box in
  steps.move_cursor_left_pane ();
  if i > 0 then steps.shift_box Next_box 1;
  let* () = steps.expect_home_box (cfg.home_start + i) in
  let* home = steps.read_pane Home_box in
  Ok (game, home)

let move_into_game steps cfg i =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* () = steps.cursor_to_first Home_box in
  steps.pickup_full_box ();
  steps.move_cursor_right_pane ();
  steps.drop_box ();
  let* () =
    steps.expect_pane_empty Home_box
      (Printf.sprintf "HOME box %d did not empty after deposit" home_box)
  in
  let* () =
    steps.expect_pane_occupied Game_box
      (Printf.sprintf "game box %d did not receive Pokémon" game_box)
  in
  steps.log
    (Printf.sprintf "Deposited HOME %d -> game box %d (%d/%d)." home_box
       game_box (i + 1) cfg.box_count);
  Ok ()

let already_deposited cfg i ~home_box ~game_box =
  Printf.sprintf
    "HOME %d is empty and game box %d holds Pokémon: already deposited (%d/%d)."
    home_box game_box (i + 1) cfg.box_count

let both_empty ~home_box ~game_box =
  Printf.sprintf "HOME box %d and game box %d are both empty%s" home_box
    game_box unsaved

let both_hold ~home_box ~game_box =
  Printf.sprintf
    "game box %d is not empty before deposit and HOME box %d holds Pokémon \
     too%s"
    game_box home_box unsaved

(* The number of boxes moved: 1, or 0 for a pair a run before deposited. *)
let deposit_one steps cfg i =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* fills = deposit_fills steps cfg i in
  match fills with
  | Empty, Holds_pokemon ->
      Result.map (fun () -> 1) (move_into_game steps cfg i)
  | Holds_pokemon, Empty ->
      steps.move_cursor_right_pane ();
      steps.log (already_deposited cfg i ~home_box ~game_box);
      Ok 0
  | Empty, Empty -> Error (both_empty ~home_box ~game_box)
  | Holds_pokemon, Holds_pokemon -> Error (both_hold ~home_box ~game_box)

let return_one steps cfg i =
  let home_last = cfg.home_start + cfg.box_count - 1 in
  let game_last = cfg.game_boxes - cfg.box_count + 1 in
  let home_box = home_last - i in
  let game_box = game_last + i in
  let* () = steps.expect_home_box home_box in
  let* () =
    steps.expect_pane_empty Home_box
      (Printf.sprintf "HOME box %d is not empty before return" home_box)
  in
  let* () =
    steps.expect_pane_occupied Game_box
      (Printf.sprintf "game box %d is empty before return" game_box)
  in
  let* () = steps.cursor_to_first Game_box in
  steps.pickup_full_box ();
  steps.move_cursor_left_pane ();
  steps.drop_box ();
  let* () =
    steps.expect_pane_occupied Home_box
      (Printf.sprintf "HOME box %d did not receive returned Pokémon" home_box)
  in
  let* () =
    steps.expect_pane_empty Game_box
      (Printf.sprintf "game box %d did not empty after return" game_box)
  in
  steps.log
    (Printf.sprintf "Returned game box %d -> HOME %d (%d/%d)." game_box home_box
       (i + 1) cfg.box_count);
  if i + 1 < cfg.box_count then (
    steps.shift_box Prev_box 1;
    steps.move_cursor_right_pane ();
    steps.shift_box Next_box 1);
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
let read_ms = 2000
let mode_press : T.t = { button = ZR; hold_ms = 100; cooldown_ms = 400 }
let max_mode_switches = 3

let ensure_multi_select ~log () =
  let rec go n =
    match Effects.await ~timeout_ms:read_ms B.multi_select with
    | Holds _ -> Ok ()
    | Timeout when n >= max_mode_switches ->
        Error
          "could not activate Green Multi-Select mode; Pokémon HOME left open, \
           unsaved"
    | Timeout ->
        log "Switching cursor to Green Multi-Select mode.";
        T.press mode_press;
        go (n + 1)
  in
  go 0

let max_switches = 10
let settle_ms = 500
let box_rounds = 30
let box_step_button = function Prev_box -> Wire.L | Next_box -> Wire.R

let box_switch_press dir : T.t =
  { button = box_step_button dir; hold_ms = 100; cooldown_ms = 350 }

let goto_home_box target =
  let rec go n =
    let* current = Box_moves.read_home_number () in
    let d = shortest_delta ~current ~target in
    if d = 0 then Ok ()
    else if n >= box_rounds then
      Error (Printf.sprintf "HOME box %d not reached (on %d)" target current)
    else
      let dir = if d > 0 then Next_box else Prev_box in
      T.press_all (T.times (min (abs d) max_switches) (box_switch_press dir));
      Switch.Switch_presses.wait settle_ms;
      go (n + 1)
  in
  go 0

let select_step button : T.t = { button; hold_ms = 80; cooldown_ms = 140 }
let select_start : T.t = { button = A; hold_ms = 100; cooldown_ms = 260 }
let select_end : T.t = { button = A; hold_ms = 100; cooldown_ms = 350 }
let drop_press : T.t = { button = A; hold_ms = 100; cooldown_ms = 480 }

let pickup_cmds =
  (select_start :: T.times (B.columns - 1) (select_step Right))
  @ T.times (B.slot_rows - 1) (select_step Down)
  @ [ select_end ]

let live_game_steps ~log ~picture : game_steps =
  {
    ensure_multi_select = ensure_multi_select ~log;
    goto_home_box;
    expect_home_box = Box_pane.expect_home_box;
    expect_pane_empty = Box_pane.expect B.pane_empty;
    expect_pane_occupied = Box_pane.expect B.pane_occupied;
    read_pane = Box_pane.read;
    cursor_to_first = Box_pane.cursor_to_first ~log;
    move_cursor_right_pane = Box_pane.to_game_pane;
    move_cursor_left_pane = Box_pane.to_home_pane;
    shift_box = (fun dir n -> T.press_all (T.times n (box_switch_press dir)));
    pickup_full_box = (fun () -> T.press_all pickup_cmds);
    drop_box = (fun () -> T.press drop_press);
    save = (fun () -> Home_bank.save ~log);
    reopen_game = (fun () -> Home_launch.open_game_from_menu ~log);
    close =
      (fun () ->
        log "Closing Pokémon HOME.";
        Switch.Game_entry.close_game ~log ~picture Home_tile.tile_color);
    log;
  }

let launch_and_sync ~log ~picture (t : Home_bank.templates) box_templates cfg =
  let game_icon = Effects.upload_template t.game_icon in
  let run_with_menus () =
    Effects.with_probes (M.probes ~game_icon) (fun () ->
        run_sync (live_game_steps ~log ~picture) cfg)
  in
  Effects.with_probes
    (B.probes box_templates @ Box_pane.cursor_probes)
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

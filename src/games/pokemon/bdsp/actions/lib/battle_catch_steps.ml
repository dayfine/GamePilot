module P = Switch.Switch_presses
module Hud = Bdsp_readers.Battle_hud
module Exp_panel = Bdsp_readers.Battle_exp_panel
module Receive = Bdsp_readers.Receive_pokemon_screen
module End = Battle_catch_end
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner
module Cursor = Battle_party_cursor
module MC = Medicine_cursor

type bag_layout = {
  ball_pocket_steps : int;
  ball_row : int;
  heal_pocket_steps : int;
  heal_row : int;
  medicines : Medicine_pocket_rows.t;
  medicine_icons : (string * string) list;
  ball_icons : (string * string) list;
}

type timing = {
  press_hold_ms : int;
  press_cooldown_ms : int;
  nav_cooldown_ms : int;
  menu_settle_ms : int;
  event_timeout_ms : int;
  dialog_advance_ms : int;
  black_hold_ms : float;
  status_cycle_ms : int;
  hud_settle_ms : float;
  end_timeout_ms : int;
}

type config = {
  picture : Wire.box;
  party_rows : int list;
  bag : bag_layout;
  timing : timing;
}

let poll_slice_ms = 500
let forced_switch_party_open_ms = 2000

let default_timing : timing =
  {
    press_hold_ms = 80;
    press_cooldown_ms = 240;
    nav_cooldown_ms = 180;
    menu_settle_ms = 450;
    event_timeout_ms = 30_000;
    dialog_advance_ms = 350;
    black_hold_ms = 200.;
    status_cycle_ms = 2200;
    hud_settle_ms = 300.;
    end_timeout_ms = 120_000;
  }

let tap t btn =
  P.press ~hold_ms:t.press_hold_ms ~cooldown_ms:t.press_cooldown_ms btn

let nav_repeat t btn count =
  for _ = 1 to max 0 count do
    P.press ~hold_ms:t.press_hold_ms ~cooldown_ms:t.nav_cooldown_ms btn
  done

let move_pockets t steps =
  if steps > 0 then nav_repeat t Wire.Right steps
  else if steps < 0 then nav_repeat t Wire.Left (-steps)

let select_party_row t row =
  nav_repeat t Wire.Down row;
  tap t Wire.A;
  tap t Wire.A

type tracker = {
  mutable subscribed : bool;
  mutable turns : int;
  mutable balls_thrown : int;
  mutable last_ball : string option;
  mutable medicines : Medicine_pocket_rows.t;
  mutable bag_row : int;
      (** The Medicine pocket's row the Bag's cursor was left on, 0 at first. *)
  icons : Medicine_icons.t;
  cursor : Cursor.t;
}

let ensure_probes cfg tr =
  if not tr.subscribed then (
    ignore
      (Effects.subscribe
         (Hud.all_battle_probes ~picture:cfg.picture
         @ Exp_panel.probes ~picture:cfg.picture)
        : string list);
    tr.subscribed <- true)

(* A catch only on the caught Pokémon's screen, never on the black screen or
   the EXP panel alone: a foe that faints (Memento, Healing Wish) shows both. *)
let battle_end ~log cfg tr m =
  let t = cfg.timing in
  End.finish ~log ~balls_thrown:tr.balls_thrown
    {
      press_hold_ms = t.press_hold_ms;
      press_cooldown_ms = t.press_cooldown_ms;
      black_hold_ms = t.black_hold_ms;
      timeout_ms = t.end_timeout_ms;
    }
    m

let action_menu_event cfg tr m =
  let t = cfg.timing in
  Battle_menu_state.read ~settle_ms:t.hud_settle_ms
    ~timeout_ms:t.event_timeout_ms ~status_cycle_ms:t.status_cycle_ms
    ~turn:tr.turns
    ~active_slot:(Cursor.active_slot tr.cursor)
    ~balls_thrown:tr.balls_thrown m
  |> Option.map (fun (s : CS.t) ->
         let medicines_left = Medicine_pocket_rows.held tr.medicines in
         Ok (CR.Action_menu { s with medicines_left }))

let inspect_frame ~log cfg tr m =
  let t = cfg.timing in
  match Hud.classify_screen m with
  | _ when Receive.shown m || Exp_panel.shown m ->
      Some (battle_end ~log cfg tr m)
  | Hud.Action_menu -> action_menu_event cfg tr m
  | Hud.Forced_switch ->
      Some
        (Ok (CR.Forced_switch { fainted_slot = Cursor.active_slot tr.cursor }))
  | Hud.Dialog ->
      P.press ~hold_ms:t.press_hold_ms ~cooldown_ms:t.dialog_advance_ms Wire.A;
      None
  | Hud.Black when tr.balls_thrown <= 0 ->
      Some (Ok (CR.Unexpected "black screen before any ball was thrown"))
  | Hud.Black -> Some (battle_end ~log cfg tr m)
  | Hud.Other -> None

let is_event_screen m =
  Hud.classify_screen m <> Hud.Other || Exp_panel.shown m || Receive.shown m

let rec poll_event ~log cfg tr deadline =
  let remaining = int_of_float (deadline -. Effects.now ()) in
  if remaining <= 0 then
    Ok (CR.Unexpected "timed out waiting for BDSP battle event")
  else
    let slice = min remaining poll_slice_ms in
    match Effects.await ~timeout_ms:slice is_event_screen with
    | Effects.Timeout -> poll_event ~log cfg tr deadline
    | Effects.Holds m -> (
        match inspect_frame ~log cfg tr m with
        | Some res -> res
        | None -> poll_event ~log cfg tr deadline)

let next_event ~log cfg tr () =
  ensure_probes cfg tr;
  let deadline = Effects.now () +. float_of_int cfg.timing.event_timeout_ms in
  poll_event ~log cfg tr deadline

let settle_after_action t = P.wait (t.menu_settle_ms * 3)

let finish_turn t tr =
  tr.turns <- tr.turns + 1;
  settle_after_action t;
  Ok CR.Done

let ( let* ) = Result.bind

let open_submenu t row =
  Battle_action_menu.open_row ~timeout_ms:t.event_timeout_ms
    ~navigate:(nav_repeat t)
    ~confirm:(fun () -> tap t Wire.A)
    ~settle_ms:t.menu_settle_ms row

let use_move ~log cfg tr move_slot =
  let t = cfg.timing and from_row = Cursor.last_move tr.cursor in
  Cursor.record_move tr.cursor move_slot;
  let* executed =
    Battle_fight_move.use ~log ~navigate:(nav_repeat t) ~tap:(tap t)
      ~picture:cfg.picture ~settle_ms:t.menu_settle_ms
      ~timeout_ms:t.event_timeout_ms ~from_row move_slot
  in
  if executed = CR.Done then finish_turn t tr else Ok executed

let throw_ball ~log cfg tr ~fallback_ball_steps name =
  let t = cfg.timing in
  log ("BDSP: X-shortcut -> throw " ^ name);
  let* () =
    Ball_cursor.turn_to ~picture:cfg.picture ~log ~icons:cfg.bag.ball_icons
      ~tap:(tap t) ~settle_ms:t.menu_settle_ms ~nav:(nav_repeat t)
      ~last_ball:tr.last_ball ~first:cfg.bag.ball_row
      ~switch:fallback_ball_steps name
  in
  tap t Wire.A;
  (* A catch needs a ball: the caught screen's probes from the first one. *)
  if tr.balls_thrown = 0 then
    ignore (Effects.subscribe (End.probes ~picture:cfg.picture) : string list);
  tr.last_ball <- Some name;
  tr.balls_thrown <- tr.balls_thrown + 1;
  finish_turn t tr

(* The list's rows before the swap, for a reader of the log to lay beside the
   screen. *)
let rows_text tr =
  String.concat "," (List.map string_of_int (Cursor.rows tr.cursor))

let open_medicine_pocket ~log cfg tr ~what =
  let t = cfg.timing and slot = Cursor.active_slot tr.cursor in
  log (Printf.sprintf "BDSP: Bag -> %s on slot %d" what slot);
  let* () = open_submenu t 2 in
  move_pockets t cfg.bag.heal_pocket_steps;
  Ok ()

let use_highlighted cfg ~check =
  let t = cfg.timing in
  Battle_medicine.use ~picture:cfg.picture ~settle_ms:t.menu_settle_ms
    ~timeout_ms:t.event_timeout_ms ~check (fun () -> tap t Wire.A)

(* The unnamed heal: nothing reads it, so the cursor moves from the row it
   was left on. *)
let heal_from_row ~log cfg tr row =
  let t = cfg.timing and from = tr.bag_row in
  let* () = open_medicine_pocket ~log cfg tr ~what:"heal" in
  log (Printf.sprintf "BDSP: Medicine row %d -> %d" from row);
  if row > from then nav_repeat t Wire.Down (row - from)
  else nav_repeat t Wire.Up (from - row);
  tr.bag_row <- row;
  let* () = use_highlighted cfg ~check:(fun () -> Ok ()) in
  finish_turn t tr

let press_list t = function
  | MC.Up -> nav_repeat t Wire.Up 1
  | MC.Down -> nav_repeat t Wire.Down 1

(* Read the list onto the medicine, and check it before each A. *)
let use_medicine ~log cfg tr name =
  let t = cfg.timing in
  match Medicine_pocket_rows.row tr.medicines name with
  | None -> Error ("BDSP: no " ^ name ^ " left in the Medicine pocket")
  | Some row ->
      let* icon = Medicine_icons.template tr.icons name in
      let* () = open_medicine_pocket ~log cfg tr ~what:name in
      let steps = MC.live_game_steps ~press:(press_list t) ~log name in
      let first = MC.toward ~cursor_row:tr.bag_row ~item_row:row in
      let* () =
        Battle_medicine.use_named ~picture:cfg.picture
          ~settle_ms:t.menu_settle_ms ~timeout_ms:t.event_timeout_ms ~icon steps
          ~name ~first (fun () -> tap t Wire.A)
      in
      tr.bag_row <- row;
      tr.medicines <- Medicine_pocket_rows.use tr.medicines name;
      finish_turn t tr

let execute_command ~log cfg tr ~fallback_ball_steps = function
  | CS.Use_move move_slot -> use_move ~log cfg tr move_slot
  | CS.Switch_to slot ->
      let t = cfg.timing and rows = rows_text tr in
      let* () = open_submenu t 1 in
      let row = Cursor.swap_to tr.cursor slot in
      log
        (Printf.sprintf "BDSP: Pokémon -> slot %d (row %d of %s)" slot row rows);
      select_party_row t row;
      finish_turn t tr
  | CS.Throw_ball name -> throw_ball ~log cfg tr ~fallback_ball_steps name
  | CS.Heal_active -> heal_from_row ~log cfg tr cfg.bag.heal_row
  | CS.Use_medicine name -> use_medicine ~log cfg tr name
  | CS.Revive _ -> Error "BDSP's catch revives no one: nothing pressed"
  | CS.Use_battle_item _ ->
      Error "BDSP's catch uses no battle item: nothing pressed"
  | CS.Run_away -> Error "BDSP's catch never runs: nothing pressed"
  | CS.Pause_for_user _ -> Ok CR.Done

let send_in ~log cfg tr slot =
  let t = cfg.timing and rows = rows_text tr in
  let row = Cursor.swap_to tr.cursor slot in
  log
    (Printf.sprintf "BDSP: forced switch -> slot %d (row %d of %s)" slot row
       rows);
  P.wait t.menu_settle_ms;
  tap t Wire.A;
  P.wait forced_switch_party_open_ms;
  select_party_row t row;
  settle_after_action t;
  Ok ()

let make ?(log = ignore) ?(initial_move_slot = 1) ?(fallback_ball_steps = 0) cfg
    : CR.game_steps =
  let cursor = Cursor.of_rows cfg.party_rows in
  if initial_move_slot <> 1 then Cursor.record_move cursor initial_move_slot;
  let tr =
    {
      subscribed = false;
      turns = 0;
      balls_thrown = 0;
      last_ball = None;
      medicines = cfg.bag.medicines;
      bag_row = 0;
      icons = Medicine_icons.make cfg.bag.medicine_icons;
      cursor;
    }
  in
  {
    next_event = next_event ~log cfg tr;
    execute = execute_command ~log cfg tr ~fallback_ball_steps;
    send_in = send_in ~log cfg tr;
  }

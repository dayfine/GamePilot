open Sv_readers
module B = Pokemon_battle.Battle
module L = Pokemon_battle.Level_up

let press_hold_ms = 80
let dialog_cooldown_ms = 250
let nav_cooldown_ms = 200
let settle_ms = 450
let bag_open_timeout_ms = 1_200
let bag_settle_ms = 1_200
let bag_apply_wait_ms = 2_000
let move_open_timeout_ms = 2_500
let refuse_check_ms = 3_200
let post_battle_a_after_ms = 65_000
let poll_ms = 120
let battle_menu_slots = 4
let party_slots = 6
let bag_slot = 2
let bag_back_attempts = 3
let submit cs = ignore (Effects.submit cs : Wire.batch_done)

let press ?(cooldown_ms = nav_cooldown_ms) b =
  submit [ Wire.press ~hold_ms:press_hold_ms ~cooldown_ms [ b ] ]

let wait_ms ms = submit [ Wire.press ~hold_ms:0 ~cooldown_ms:ms [] ]
let now_ms () = int_of_float (Effects.now ())
let read_frame () = Switch.Fresh_frame.read ()

let overworld_shown () =
  Option.fold ~none:false ~some:Overworld.shown (read_frame ())

let battle_menu () = Option.bind (read_frame ()) Battle_menu.read
let move_menu () = Option.bind (read_frame ()) Battle_move_menu.read
let party_menu () = Option.bind (read_frame ()) Battle_party_menu.read

let probes ?(with_hp = false) ~picture () =
  Overworld.probes ~picture
  @ Battle_menu.probes ~picture
  @ Battle_move_menu.probes ~picture
  @ Battle_party_menu.probes ~picture
  @ if with_hp then Battle_hp.probes ~picture else []

let wait_until ~timeout_ms pred =
  let deadline = now_ms () + timeout_ms in
  let rec loop () =
    match pred () with
    | Some v -> Some v
    | None when now_ms () >= deadline -> None
    | None ->
        wait_ms poll_ms;
        loop ()
  in
  loop ()

let step_cursor ~read ~max_steps target =
  let rec loop steps =
    match wait_until ~timeout_ms:settle_ms read with
    | Some cur when cur = target -> true
    | Some cur when steps < max_steps ->
        press (if target > cur then Wire.Down else Wire.Up);
        loop (steps + 1)
    | _ -> false
  in
  loop 0

let confirm_switch_in ~seen_battle =
  match read_frame () with
  | Some m
    when Option.is_some (Battle_party_menu.read m)
         && Option.is_none (Battle_menu.read m) ->
      seen_battle := true;
      `Event B.Switch_in
  | _ -> `Retry

let poll_menu ~seen_battle =
  match read_frame () with
  | Some m when Option.is_some (Battle_menu.read m) ->
      seen_battle := true;
      `Event B.Action_menu
  | Some m when Option.is_some (Battle_party_menu.read m) ->
      confirm_switch_in ~seen_battle
  | _ -> `Advance

let poll_event ~seen_battle =
  match read_frame () with
  | Some m when Option.is_some (Battle_menu.read m) ->
      seen_battle := true;
      `Event B.Action_menu
  | Some m when Option.is_some (Battle_party_menu.read m) ->
      confirm_switch_in ~seen_battle
  | Some m when !seen_battle && Overworld.shown m ->
      wait_ms settle_ms;
      if overworld_shown () then `Event B.Battle_over else `Retry
  | _ -> poll_menu ~seen_battle

let advance_button ~seen_battle ~confirm_intro ~start now =
  let confirm =
    if !seen_battle then now - start >= post_battle_a_after_ms
    else confirm_intro
  in
  if confirm then Wire.A else Wire.B

let next_event ~seen_battle ~confirm_intro ~timeout_ms =
  let start = now_ms () in
  let deadline = start + timeout_ms in
  let rec loop () =
    match poll_event ~seen_battle with
    | `Event ev -> ev
    | `Retry -> loop ()
    | `Advance when now_ms () >= deadline -> B.Timed_out
    | `Advance ->
        press ~cooldown_ms:dialog_cooldown_ms
          (advance_button ~seen_battle ~confirm_intro ~start (now_ms ()));
        loop ()
  in
  loop ()

let back_to_battle_menu () =
  press ~cooldown_ms:settle_ms Wire.B;
  ignore (wait_until ~timeout_ms:move_open_timeout_ms battle_menu)

let move_or_action_menu () =
  if Option.is_some (move_menu ()) then Some `Move
  else if Option.is_some (battle_menu ()) then Some `Action
  else None

let confirm_move ~log ~terastallize ~terastallized slot =
  if terastallize && not !terastallized then (
    log "SV battle: Terastallizing active Pokemon";
    press ~cooldown_ms:settle_ms Wire.R;
    terastallized := true);
  press ~cooldown_ms:settle_ms Wire.A;
  press ~cooldown_ms:settle_ms Wire.B;
  match wait_until ~timeout_ms:refuse_check_ms move_or_action_menu with
  | Some `Move ->
      log
        (Printf.sprintf "SV battle: move slot %d refused (disabled/0 PP)" slot);
      back_to_battle_menu ();
      B.Refused
  | Some `Action ->
      log
        (Printf.sprintf
           "SV battle: move slot %d refused (backed out to action menu)" slot);
      B.Refused
  | None -> B.Chosen

let pick_move_slot ~log ~terastallize ~terastallized slot =
  if step_cursor ~read:move_menu ~max_steps:4 slot then
    confirm_move ~log ~terastallize ~terastallized slot
  else (
    log (Printf.sprintf "SV battle: move slot %d unavailable" slot);
    back_to_battle_menu ();
    B.Refused)

let use_move ~log ~terastallize ~terastallized ~slot ~target:_ ~expect:_ =
  ignore (step_cursor ~read:battle_menu ~max_steps:4 0);
  press ~cooldown_ms:settle_ms Wire.A;
  match wait_until ~timeout_ms:move_open_timeout_ms move_menu with
  | None -> B.Not_done "SV move menu did not open"
  | Some _ -> pick_move_slot ~log ~terastallize ~terastallized slot

let confirm_send_in ~log slot =
  log (Printf.sprintf "SV battle: sending in party slot %d" slot);
  press ~cooldown_ms:settle_ms Wire.A;
  press ~cooldown_ms:settle_ms Wire.A;
  wait_ms settle_ms;
  if Option.is_none (party_menu ()) then true
  else (
    press ~cooldown_ms:settle_ms Wire.B;
    false)

let send_in_slot ~log slot =
  step_cursor ~read:party_menu ~max_steps:party_slots slot
  && confirm_send_in ~log slot

let send_in ~log ~slot =
  let backups = List.init (party_slots - 1) (fun index -> index + 1) in
  send_in_slot ~log slot
  || List.exists
       (fun backup -> backup <> slot && send_in_slot ~log backup)
       backups

let rec press_times n button =
  if n > 0 then (
    press button;
    press_times (n - 1) button)

let battle_menu_closed () =
  if Option.is_none (battle_menu ()) then Some () else None

let rec back_out_bag attempts =
  if attempts > 0 && Option.is_none (battle_menu ()) then (
    press ~cooldown_ms:settle_ms Wire.B;
    back_out_bag (attempts - 1))

let apply_heal_item ~log target_slot =
  press ~cooldown_ms:settle_ms Wire.A;
  press_times target_slot Wire.Down;
  press ~cooldown_ms:bag_apply_wait_ms Wire.A;
  log "SV battle: used healing item";
  true

let use_item ~log (item : unit B.item) =
  ignore (step_cursor ~read:battle_menu ~max_steps:battle_menu_slots bag_slot);
  press ~cooldown_ms:settle_ms Wire.A;
  ignore (wait_until ~timeout_ms:bag_open_timeout_ms battle_menu_closed);
  wait_ms bag_settle_ms;
  press_times item.row Wire.Down;
  press ~cooldown_ms:settle_ms Wire.A;
  match wait_until ~timeout_ms:move_open_timeout_ms party_menu with
  | Some _ -> apply_heal_item ~log (Option.value ~default:0 item.on_slot)
  | None ->
      back_out_bag bag_back_attempts;
      log "SV battle: bag item unavailable";
      false

let active_hp_low () =
  Option.fold ~none:false ~some:Battle_hp.is_low (read_frame ())

let noop_level_up : L.game_steps =
  {
    next = (fun () -> L.Back);
    open_list = (fun () -> false);
    read_list = (fun () -> { L.offered = None; known = [] });
    forget = (fun _ -> false);
    leave_list = (fun () -> false);
    decline = (fun () -> false);
    evolution = (fun ~cancel:_ -> L.Ended);
    log = ignore;
  }

let make ?(terastallize = false) ?(confirm_intro = false) ~log () :
    unit B.game_steps =
  let seen_battle = ref false in
  let terastallized = ref false in
  {
    next_event = next_event ~seen_battle ~confirm_intro;
    use_move = use_move ~log ~terastallize ~terastallized;
    switch_to = (fun ~slot:_ -> false);
    send_in = send_in ~log;
    run = (fun () -> ());
    use_item = use_item ~log;
    level_up = noop_level_up;
    answer_use_next = (fun _ -> press ~cooldown_ms:dialog_cooldown_ms Wire.B);
    active_hp_low;
  }

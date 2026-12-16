module TC = Frlg_readers.Trade_center
module Multi_console_run = Live_run.Multi_console_run

let ( let* ) = Result.bind

type config = {
  button_hold_ms : int;
  tap_cooldown_ms : int;
  dialog_cooldown_ms : int;
  walk_hold_ms : int;
  screen_timeout_ms : int;
  desk_timeout_ms : int;
  trade_timeout_ms : int;
  poll_timeout_ms : int;
  max_dialog_presses : int;
  max_cursor_steps : int;
}

let default_config =
  {
    button_hold_ms = 120;
    tap_cooldown_ms = 200;
    dialog_cooldown_ms = 400;
    walk_hold_ms = 350;
    screen_timeout_ms = 5000;
    desk_timeout_ms = 30000;
    trade_timeout_ms = 90000;
    poll_timeout_ms = 500;
    max_dialog_presses = 30;
    max_cursor_steps = 12;
  }

let grid_cols = 2
let one_step = 1

let press_btn ~hold_ms ~cooldown_ms btn =
  ignore (Effects.submit [ Wire.press ~hold_ms ~cooldown_ms [ btn ] ])

let tap c btn =
  press_btn ~hold_ms:c.button_hold_ms ~cooldown_ms:c.tap_cooldown_ms btn

let dialog_press c btn =
  press_btn ~hold_ms:c.button_hold_ms ~cooldown_ms:c.dialog_cooldown_ms btn

let await_screen ~timeout_ms ~label pred =
  match Effects.await ~timeout_ms (fun m -> pred (TC.classify m)) with
  | Effects.Holds m -> Ok (TC.classify m)
  | Effects.Timeout -> Error (Printf.sprintf "%s: timed out" label)

let slot_coords slot =
  let idx = slot - Trade_plan.min_slot in
  (idx / grid_cols, idx mod grid_cols)

let next_cursor_button ~current ~target_slot =
  match current with
  | TC.Cancel -> Some Wire.Up
  | TC.Slot cur when cur = target_slot -> None
  | TC.Slot cur ->
      let r, c = slot_coords cur in
      let tr, tc = slot_coords target_slot in
      if c < tc then Some Wire.Right
      else if c > tc then Some Wire.Left
      else if r < tr then Some Wire.Down
      else Some Wire.Up

let current_screen () =
  match Effects.read () with Some m -> TC.classify m | None -> TC.Other

let answer_yes_step config is_yes =
  if not is_yes then tap config Wire.Up;
  dialog_press config Wire.A

let is_desk_screen = function
  | TC.Trade_table _ | TC.Black_fade | TC.Confirm_yes_no _ | TC.Dialog_prompt _
    ->
      true
  | TC.Action_menu _ | TC.Evolution | TC.Other -> false

let rec desk_loop config remaining answered_yes =
  if remaining <= 0 then Error "enter_desk: exceeded dialog step limit"
  else
    let* scr =
      await_screen ~timeout_ms:config.desk_timeout_ms ~label:"enter_desk"
        is_desk_screen
    in
    match scr with
    | TC.Trade_table _ | TC.Black_fade -> Ok ()
    | TC.Confirm_yes_no (Some is_yes)
    | TC.Dialog_prompt { yes_no = Some is_yes; _ } ->
        answer_yes_step config is_yes;
        desk_loop config (remaining - one_step) true
    | TC.Dialog_prompt { advance_arrow = false; yes_no = None }
      when answered_yes ->
        Ok ()
    | TC.Dialog_prompt { advance_arrow = false; yes_no = None } ->
        Effects.renew_lease ();
        desk_loop config (remaining - one_step) false
    | _ ->
        dialog_press config Wire.A;
        desk_loop config (remaining - one_step) answered_yes

let enter_desk config () =
  match current_screen () with
  | TC.Trade_table _ -> Ok ()
  | _ ->
      dialog_press config Wire.A;
      desk_loop config config.max_dialog_presses false

let rec seat_loop config remaining =
  match current_screen () with
  | TC.Trade_table _ -> Ok ()
  | _ when remaining <= 0 -> Error "seat_at_table: Trade Table did not appear"
  | TC.Black_fade ->
      let* _ =
        await_screen ~timeout_ms:config.desk_timeout_ms ~label:"seat_at_table"
          (fun s -> s <> TC.Black_fade)
      in
      seat_loop config (remaining - one_step)
  | TC.Dialog_prompt { advance_arrow = true; _ } ->
      dialog_press config Wire.A;
      seat_loop config (remaining - one_step)
  | _ ->
      press_btn ~hold_ms:config.walk_hold_ms ~cooldown_ms:config.tap_cooldown_ms
        Wire.Up;
      dialog_press config Wire.A;
      ignore
        (Effects.await ~timeout_ms:config.poll_timeout_ms TC.trade_table_shows);
      seat_loop config (remaining - one_step)

let seat_at_table config () = seat_loop config config.max_dialog_presses
let has_cursor = function TC.Trade_table (Some _) -> true | _ -> false
let has_action = function TC.Action_menu (Some _) -> true | _ -> false

let nav_next config target_slot = function
  | TC.Trade_table (Some current) -> (
      match next_cursor_button ~current ~target_slot with
      | None -> Ok `Done
      | Some btn ->
          tap config btn;
          Ok `More)
  | _ -> Error "select_party_slot: lost Trade Table cursor"

let rec nav_loop config target_slot remaining =
  if remaining <= 0 then
    Error (Printf.sprintf "select_party_slot %d: cursor limit" target_slot)
  else
    let* scr =
      await_screen ~timeout_ms:config.screen_timeout_ms
        ~label:"select_party_slot" has_cursor
    in
    match nav_next config target_slot scr with
    | Ok `Done -> Ok ()
    | Ok `More -> nav_loop config target_slot (remaining - one_step)
    | Error _ as err -> err

let rec action_loop config remaining =
  if remaining <= 0 then
    Error "select_party_slot: TRADE menu option did not appear"
  else
    let* scr =
      await_screen ~timeout_ms:config.screen_timeout_ms
        ~label:"select_party_slot.action" has_action
    in
    match scr with
    | TC.Action_menu (Some TC.Trade) ->
        tap config Wire.A;
        Ok ()
    | TC.Action_menu (Some TC.Summary) ->
        tap config Wire.Down;
        action_loop config (remaining - one_step)
    | _ -> Error "select_party_slot: unexpected screen in action menu"

let select_party_slot config slot =
  if slot < Trade_plan.min_slot || slot > Trade_plan.max_slot then
    Error (Printf.sprintf "select_party_slot: slot %d out of range" slot)
  else
    let* () = nav_loop config slot config.max_cursor_steps in
    tap config Wire.A;
    action_loop config config.max_cursor_steps

let is_yes_no_screen = function
  | TC.Confirm_yes_no (Some _) | TC.Dialog_prompt { yes_no = Some _; _ } -> true
  | _ -> false

let rec confirm_loop config ~label remaining =
  if remaining <= 0 then Error (label ^ ": could not select YES")
  else
    let* scr =
      await_screen ~timeout_ms:config.screen_timeout_ms ~label is_yes_no_screen
    in
    match scr with
    | TC.Confirm_yes_no (Some true) | TC.Dialog_prompt { yes_no = Some true; _ }
      ->
        dialog_press config Wire.A;
        Ok ()
    | TC.Confirm_yes_no (Some false)
    | TC.Dialog_prompt { yes_no = Some false; _ } ->
        tap config Wire.Up;
        confirm_loop config ~label (remaining - one_step)
    | _ -> Error (label ^ ": unexpected confirmation screen")

let confirm_trade config () =
  confirm_loop config ~label:"confirm_trade" config.max_cursor_steps

let step_trade_wait config ~allow_evolution ~saw_away ~evolved = function
  | TC.Trade_table _ | TC.Action_menu _ ->
      if saw_away then `Done evolved else `Continue (false, evolved)
  | TC.Black_fade | TC.Other ->
      Effects.renew_lease ();
      `Continue (true, evolved)
  | TC.Evolution when allow_evolution ->
      Effects.renew_lease ();
      `Continue (true, true)
  | TC.Evolution ->
      dialog_press config Wire.B;
      `Continue (true, evolved)
  | TC.Dialog_prompt { advance_arrow = false; yes_no = None } ->
      Effects.renew_lease ();
      `Continue (true, evolved)
  | TC.Dialog_prompt _ | TC.Confirm_yes_no _ ->
      dialog_press config Wire.A;
      `Continue (true, evolved)

let poll_trade_step config ~allow_evolution ~saw_away ~evolved =
  match Effects.await ~timeout_ms:config.poll_timeout_ms (fun _ -> true) with
  | Effects.Timeout ->
      Effects.renew_lease ();
      `Continue (saw_away, evolved)
  | Effects.Holds m ->
      step_trade_wait config ~allow_evolution ~saw_away ~evolved (TC.classify m)

let rec wait_loop config ~allow_evolution ~deadline saw_away evolved =
  if Effects.now () > deadline then
    Error "wait_trade_and_evolution: timed out waiting for Trade Table"
  else
    match poll_trade_step config ~allow_evolution ~saw_away ~evolved with
    | `Done did_evolve -> Ok did_evolve
    | `Continue (away, evo) ->
        wait_loop config ~allow_evolution ~deadline away evo

let wait_trade_and_evolution config ~allow_evolution =
  let deadline = Effects.now () +. float_of_int config.trade_timeout_ms in
  wait_loop config ~allow_evolution ~deadline false false

let is_table = function TC.Trade_table _ -> true | _ -> false
let is_left = function TC.Black_fade | TC.Other -> true | _ -> false

let exit_trade_table config () =
  let* scr =
    await_screen ~timeout_ms:config.screen_timeout_ms ~label:"exit" is_table
  in
  dialog_press config
    (match scr with TC.Trade_table (Some TC.Cancel) -> Wire.A | _ -> Wire.B);
  let* () =
    confirm_loop config ~label:"exit_trade_table" config.max_cursor_steps
  in
  Result.map ignore
    (await_screen ~timeout_ms:config.screen_timeout_ms ~label:"exit.leave"
       is_left)

let live_game_steps ?(config = default_config) () : Link_trade.game_steps =
  {
    enter_desk = enter_desk config;
    seat_at_table = seat_at_table config;
    select_party_slot = select_party_slot config;
    confirm_trade = confirm_trade config;
    wait_trade_and_evolution = wait_trade_and_evolution config;
    exit_trade_table = exit_trade_table config;
    renew_lease = (fun () -> Effects.renew_lease ());
  }

let validate_context_slots (ctx : Multi_console_run.context) =
  let slot_name (sd : Multi_console_run.slot_daemon) = sd.config.slot in
  let names = List.map slot_name ctx.daemons in
  let valid =
    List.length names = List.length Link_trade.roles
    && List.mem Link_trade.left_slot names
    && List.mem Link_trade.right_slot names
  in
  if valid then Ok ()
  else
    Error
      ("frlg.link_trade requires slots [left; right], got ["
     ^ String.concat "; " names ^ "]")

let run_slot_with_probes worker ~scope ~(slot : Multi_console_run.slot_daemon) =
  Effects.with_probes TC.probes (fun () -> worker ~scope ~slot:slot.config.slot)

let run_on_consoles ?(config = default_config) ?timeouts ?lease_interval_s
    ~steps (ctx : Multi_console_run.context) (plan : Trade_plan.t) =
  let* () = validate_context_slots ctx in
  let run_parallel worker =
    Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Fail_fast
      (run_slot_with_probes worker)
  in
  let steps_for_slot _ = live_game_steps ~config () in
  Link_trade.run_with_runner ~log:ctx.coord_log ?timeouts ?lease_interval_s
    ~run_parallel ~steps_for_slot plan

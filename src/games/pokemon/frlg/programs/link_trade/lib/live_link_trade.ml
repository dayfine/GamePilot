module Multi_console_run = Live_run.Multi_console_run

let ( let* ) = Result.bind

type config = Link_input.config

let default_config = Link_input.default_config
let next_cursor_button = Trade_screen_steps.next_cursor_button

let live_game_steps ?(config = default_config) ~role () : Link_trade.game_steps
    =
  {
    enter_desk = Desk_link.enter config ~role;
    seat_at_table = Desk_link.seat config ~role;
    select_party_slot = Trade_screen_steps.select config;
    confirm_trade = Trade_screen_steps.confirm config;
    wait_trade_and_evolution = Trade_screen_steps.wait_trade config;
    exit_trade_table = Trade_screen_steps.exit config;
    leave_trade_center = Room_leave.leave config ~role;
    renew_lease = (fun () -> Effects.renew_lease ());
  }

let role_of_slot slot =
  if slot = Link_trade.left_slot then Link_trade.Left else Link_trade.Right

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

let run_slot_with_probes ?report worker ~scope
    ~(slot : Multi_console_run.slot_daemon) =
  let name = slot.config.slot in
  Effects.with_probes Link_input.probes (fun () ->
      let result = worker ~scope ~slot:name in
      Option.iter
        (fun report ->
          Result.iter_error (Trade_report.fail_slot report ~slot:name) result)
        report;
      result)

let run_on_consoles ?(config = default_config) ?timeouts ?lease_interval_s
    ?report ~steps (ctx : Multi_console_run.context) (plan : Trade_plan.t) =
  let* () = validate_context_slots ctx in
  let run_parallel worker =
    Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Fail_fast
      (run_slot_with_probes ?report worker)
  in
  let steps_for_slot slot =
    let live = live_game_steps ~config ~role:(role_of_slot slot) () in
    match report with
    | Some report -> Trade_report.game_steps report ~slot live
    | None -> live
  in
  Link_trade.run_with_runner ~log:ctx.coord_log ?timeouts ?lease_interval_s
    ~run_parallel ~steps_for_slot plan

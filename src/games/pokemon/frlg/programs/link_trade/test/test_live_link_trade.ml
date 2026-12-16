open OUnit2
open Matchers
module TC = Frlg_readers.Trade_center
module TP = Frlg_link_trade.Trade_plan
module LT = Frlg_link_trade.Link_trade
module Live = Frlg_link_trade.Live_link_trade
module Multi_console_run = Live_run.Multi_console_run
module Daemon_process = Live_run.Daemon_process

let unwrap_ok = function
  | Ok v -> v
  | Error msg -> assert_failure ("unexpected Error: " ^ msg)

let rgb r g b : Wire.rgb = { r; g; b }

let stats id ~r ~g ~b =
  (id, Wire.Color_stats { mean = rgb r g b; stddev = rgb 1. 1. 1. })

let count id ~share ?mean () = (id, Wire.Color_count { fraction = share; mean })
let mk_frame seq t_ms probes : Effects.measurements = { seq; t_ms; probes }

let header_probes =
  [
    stats TC.header_left_id ~r:38. ~g:118. ~b:212.;
    stats TC.header_right_id ~r:40. ~g:120. ~b:210.;
  ]

let unselected_slots =
  List.init 6 (fun i -> stats (TC.slot_probe_id (i + 1)) ~r:80. ~g:120. ~b:170.)
  @ [ stats TC.cancel_probe_id ~r:80. ~g:120. ~b:170. ]

let highlight_id id = stats id ~r:240. ~g:110. ~b:50.

let dialog_probes =
  [
    stats "dialog.right" ~r:250. ~g:250. ~b:250.;
    stats "dialog.top" ~r:250. ~g:250. ~b:250.;
    stats "dialog.bottom" ~r:250. ~g:250. ~b:250.;
    stats "dialog.frame" ~r:210. ~g:215. ~b:220.;
  ]

let yes_no_probes ~is_yes =
  [
    stats "dialog.selection" ~r:250. ~g:250. ~b:250.;
    count "dialog.yes_no.row0" ~share:(if is_yes then 0.25 else 0.0) ();
    count "dialog.yes_no.row1" ~share:(if is_yes then 0.0 else 0.25) ();
  ]

let probes_of_screen = function
  | TC.Trade_table cursor ->
      let slots =
        match cursor with
        | None -> unselected_slots
        | Some (TC.Slot n) ->
            let target = TC.slot_probe_id n in
            List.map
              (fun ((id, _) as p) -> if id = target then highlight_id id else p)
              unselected_slots
        | Some TC.Cancel ->
            List.map
              (fun ((id, _) as p) ->
                if id = TC.cancel_probe_id then highlight_id id else p)
              unselected_slots
      in
      header_probes @ slots
  | TC.Action_menu choice ->
      let r0, r1 =
        match choice with
        | Some TC.Summary -> (0.25, 0.0)
        | Some TC.Trade -> (0.0, 0.25)
        | None -> (0.0, 0.0)
      in
      header_probes
      @ [
          stats TC.action_box_id ~r:250. ~g:250. ~b:250.;
          count "trade_center.action.row0" ~share:r0 ();
          count "trade_center.action.row1" ~share:r1 ();
        ]
  | TC.Confirm_yes_no (Some is_yes) ->
      header_probes @ dialog_probes @ yes_no_probes ~is_yes
  | TC.Confirm_yes_no None -> header_probes @ dialog_probes
  | TC.Evolution ->
      [
        stats "battle.box.top" ~r:40. ~g:81. ~b:106.;
        stats "battle.box.right" ~r:40. ~g:81. ~b:106.;
        stats "battle.box.line" ~r:250. ~g:250. ~b:250.;
        stats "battle.box.gold" ~r:210. ~g:166. ~b:50.;
      ]
  | TC.Dialog_prompt { advance_arrow; yes_no } ->
      let arrow =
        if advance_arrow then
          [ count "dialog.arrow" ~share:0.02 ~mean:(rgb 230. 30. 30.) () ]
        else []
      in
      let yn =
        match yes_no with Some is_yes -> yes_no_probes ~is_yes | None -> []
      in
      dialog_probes @ arrow @ yn
  | TC.Black_fade ->
      [ stats Frlg_readers.Screen_facts.fade_id ~r:0. ~g:0. ~b:0. ]
  | TC.Other -> []

type console_phase =
  | Desk_idle
  | Desk_page
  | Desk_save_prompt of bool
  | Desk_standby
  | Room_overworld
  | Table of TC.cursor
  | Menu of { slot : int; choice : TC.action_choice }
  | Trade_confirm of { slot : int; is_yes : bool }
  | Trade_anim of { slot : int; pending : TC.screen list }
  | Exit_confirm of bool
  | Exited

type sim = {
  mutable phase : console_phase;
  mutable seq : int;
  mutable t_ms : float;
  mutable trade_index : int;
  mutable offered_slots : int list;
  mutable leases : int;
  mutable subscribed : int;
  mutable unsubscribed : int;
  mutable evo_b_pressed : bool;
  evolve_on_trade : int -> bool;
  confirm_starts_no : bool;
}

let make_sim ?(confirm_starts_no = false) ~evolve_on_trade () =
  {
    phase = Desk_idle;
    seq = 0;
    t_ms = 0.;
    trade_index = 0;
    offered_slots = [];
    leases = 0;
    subscribed = 0;
    unsubscribed = 0;
    evo_b_pressed = false;
    evolve_on_trade;
    confirm_starts_no;
  }

let screen_of_phase = function
  | Desk_idle | Room_overworld -> TC.Other
  | Desk_page -> TC.Dialog_prompt { advance_arrow = true; yes_no = None }
  | Desk_save_prompt is_yes ->
      TC.Dialog_prompt { advance_arrow = false; yes_no = Some is_yes }
  | Desk_standby -> TC.Dialog_prompt { advance_arrow = false; yes_no = None }
  | Table cur -> TC.Trade_table (Some cur)
  | Menu { choice; _ } -> TC.Action_menu (Some choice)
  | Trade_confirm { is_yes; _ } -> TC.Confirm_yes_no (Some is_yes)
  | Trade_anim { pending = h :: _; _ } -> h
  | Trade_anim { slot; pending = [] } -> TC.Trade_table (Some (TC.Slot slot))
  | Exit_confirm is_yes -> TC.Confirm_yes_no (Some is_yes)
  | Exited -> TC.Black_fade

let move_grid cur btn =
  match (cur, btn) with
  | TC.Cancel, Wire.Up -> TC.Slot 5
  | TC.Slot s, Wire.Right when s mod 2 = 1 -> TC.Slot (s + 1)
  | TC.Slot s, Wire.Left when s mod 2 = 0 -> TC.Slot (s - 1)
  | TC.Slot s, Wire.Down when s <= 4 -> TC.Slot (s + 2)
  | TC.Slot s, Wire.Up when s >= 3 -> TC.Slot (s - 2)
  | _ -> cur

let apply_button sim btn =
  match (sim.phase, btn) with
  | Desk_idle, Wire.A -> sim.phase <- Desk_page
  | Desk_page, Wire.A -> sim.phase <- Desk_save_prompt true
  | Desk_save_prompt false, Wire.Up -> sim.phase <- Desk_save_prompt true
  | Desk_save_prompt true, Wire.A -> sim.phase <- Desk_standby
  | Desk_standby, Wire.Up -> sim.phase <- Room_overworld
  | Room_overworld, Wire.A -> sim.phase <- Table (TC.Slot 1)
  | Table cur, (Wire.Up | Wire.Down | Wire.Left | Wire.Right) ->
      sim.phase <- Table (move_grid cur btn)
  | Table (TC.Slot slot), Wire.A ->
      sim.phase <- Menu { slot; choice = TC.Summary }
  | Table TC.Cancel, Wire.A | Table _, Wire.B -> sim.phase <- Exit_confirm true
  | Menu m, Wire.Down -> sim.phase <- Menu { m with choice = TC.Trade }
  | Menu m, Wire.Up -> sim.phase <- Menu { m with choice = TC.Summary }
  | Menu { slot; choice = TC.Trade }, Wire.A ->
      sim.offered_slots <- slot :: sim.offered_slots;
      sim.phase <- Trade_confirm { slot; is_yes = not sim.confirm_starts_no }
  | Trade_confirm c, Wire.Up ->
      sim.phase <- Trade_confirm { c with is_yes = true }
  | Trade_confirm { slot; is_yes = true }, Wire.A ->
      sim.trade_index <- sim.trade_index + 1;
      let pending =
        if sim.evolve_on_trade sim.trade_index then
          [
            TC.Black_fade;
            TC.Evolution;
            TC.Evolution;
            TC.Dialog_prompt { advance_arrow = true; yes_no = None };
          ]
        else [ TC.Black_fade ]
      in
      sim.phase <- Trade_anim { slot; pending }
  | Trade_anim { slot; pending = TC.Evolution :: _ }, Wire.B ->
      sim.evo_b_pressed <- true;
      sim.phase <- Table (TC.Slot slot)
  | Trade_anim { slot; pending = TC.Dialog_prompt _ :: rest }, Wire.A ->
      sim.phase <-
        (if rest = [] then Table (TC.Slot slot)
         else Trade_anim { slot; pending = rest })
  | Exit_confirm false, Wire.Up -> sim.phase <- Exit_confirm true
  | Exit_confirm true, Wire.A -> sim.phase <- Exited
  | _ -> ()

let tick_passive sim =
  match sim.phase with
  | Trade_anim { slot; pending = (TC.Black_fade | TC.Evolution) :: rest } ->
      sim.phase <-
        (if rest = [] then Table (TC.Slot slot)
         else Trade_anim { slot; pending = rest })
  | Trade_anim { slot; pending = [] } -> sim.phase <- Table (TC.Slot slot)
  | _ -> ()

let current_frame sim =
  mk_frame sim.seq sim.t_ms (probes_of_screen (screen_of_phase sim.phase))

let extract_buttons cmds =
  List.concat_map
    (function Wire.Press { buttons; _ } -> buttons | Wire.Wait _ -> [])
    cmds

let run_scripted sim f =
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : a) =
            Some
              (fun (k : (a, _) Effect.Deep.continuation) ->
                Effect.Deep.continue k v)
          in
          match eff with
          | Effects.Subscribe probes ->
              sim.subscribed <- sim.subscribed + 1;
              answer (List.map (fun (p : Wire.probe_spec) -> p.id) probes)
          | Effects.Unsubscribe ids ->
              sim.unsubscribed <- sim.unsubscribed + 1;
              answer ids
          | Effects.Now -> answer sim.t_ms
          | Effects.Read -> answer (Some (current_frame sim))
          | Effects.Renew_lease _ ->
              sim.leases <- sim.leases + 1;
              tick_passive sim;
              answer ()
          | Effects.Submit cmds ->
              List.iter (apply_button sim) (extract_buttons cmds);
              sim.seq <- sim.seq + 1;
              sim.t_ms <- sim.t_ms +. 16.0;
              answer
                {
                  Wire.batch_id = string_of_int sim.seq;
                  seq = sim.seq;
                  t_ms = sim.t_ms;
                }
          | Effects.Await (pred, timeout_ms) ->
              let max_steps = max 1 (timeout_ms / 16) in
              let rec poll steps_left =
                let m = current_frame sim in
                if pred m then (
                  sim.seq <- sim.seq + 1;
                  sim.t_ms <- sim.t_ms +. 16.0;
                  Effects.Holds m)
                else if steps_left <= 0 then Effects.Timeout
                else (
                  tick_passive sim;
                  sim.seq <- sim.seq + 1;
                  sim.t_ms <- sim.t_ms +. 16.0;
                  poll (steps_left - 1))
              in
              answer (poll max_steps)
          | _ -> None);
    }

let fast_config =
  {
    Live.default_config with
    button_hold_ms = 10;
    tap_cooldown_ms = 10;
    dialog_cooldown_ms = 10;
    walk_hold_ms = 10;
    screen_timeout_ms = 500;
    desk_timeout_ms = 500;
    trade_timeout_ms = 1000;
    poll_timeout_ms = 64;
  }

let test_grid_navigation _ =
  assert_that
    (Live.next_cursor_button ~current:(TC.Slot 1) ~target_slot:1)
    (equal_to None);
  assert_that
    (Live.next_cursor_button ~current:(TC.Slot 1) ~target_slot:4)
    (equal_to (Some Wire.Right));
  assert_that
    (Live.next_cursor_button ~current:(TC.Slot 2) ~target_slot:4)
    (equal_to (Some Wire.Down));
  assert_that
    (Live.next_cursor_button ~current:(TC.Slot 6) ~target_slot:3)
    (equal_to (Some Wire.Left));
  assert_that
    (Live.next_cursor_button ~current:(TC.Slot 5) ~target_slot:3)
    (equal_to (Some Wire.Up));
  assert_that
    (Live.next_cursor_button ~current:TC.Cancel ~target_slot:1)
    (equal_to (Some Wire.Up))

let temp_dir () =
  let path = Filename.temp_file "live_link_trade_" "" in
  Sys.remove path;
  path

let slot_cfg slot : Multi_console_run.slot_config =
  {
    slot;
    role = slot;
    target = Daemon_process.dry_run (Daemon_process.Replay "");
    viewport = None;
    daemon_flags = [];
    watch = None;
    options = [];
  }

let test_end_to_end_two_slot_trade _ =
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:4,5:2") ]) in
  let left_sim =
    make_sim ~confirm_starts_no:true ~evolve_on_trade:(fun _ -> false) ()
  in
  let right_sim = make_sim ~evolve_on_trade:(fun idx -> idx = 1) () in
  let next_pid = ref 200 in
  let runner_steps : int Multi_console_run.runner_steps =
    {
      start_daemon =
        (fun ~slot:_ ~paths ->
          incr next_pid;
          Ok
            {
              Daemon_process.pid = !next_pid;
              out_file = paths.out_file;
              port = 49000 + !next_pid;
              watch_port = None;
              claim = None;
            });
      stop_daemon = (fun _ -> ());
      run_session =
        (fun ~scope:_ ~slot body ->
          let sim =
            if slot.config.slot = LT.left_slot then left_sim else right_sim
          in
          run_scripted sim body);
    }
  in
  let timeouts =
    { LT.desk_s = 5.0; offer_s = 5.0; trade_s = 5.0; exit_s = 5.0 }
  in
  let dir = temp_dir () in
  let slots = [ slot_cfg LT.left_slot; slot_cfg LT.right_slot ] in
  let summary =
    unwrap_ok
      (Multi_console_run.with_run ~steps:runner_steps ~dir ~slots (fun ctx ->
           Live.run_on_consoles ~config:fast_config ~timeouts
             ~lease_interval_s:0.01 ~steps:runner_steps ctx plan))
  in
  assert_that summary.trades_completed (equal_to ~printer:string_of_int 2);
  assert_that summary.left_evolutions (equal_to ~printer:string_of_int 0);
  assert_that summary.right_evolutions (equal_to ~printer:string_of_int 1);
  assert_that (List.rev left_sim.offered_slots) (equal_to [ 1; 5 ]);
  assert_that (List.rev right_sim.offered_slots) (equal_to [ 4; 2 ]);
  assert_that right_sim.evo_b_pressed (equal_to false);
  assert_that left_sim.subscribed (equal_to ~printer:string_of_int 1);
  assert_that left_sim.unsubscribed (equal_to ~printer:string_of_int 1);
  assert_that right_sim.subscribed (equal_to ~printer:string_of_int 1);
  assert_that right_sim.unsubscribed (equal_to ~printer:string_of_int 1);
  assert_bool "right should renew lease during evolution wait"
    (right_sim.leases >= 1)

let test_disallow_evolution_presses_b _ =
  let sim = make_sim ~evolve_on_trade:(fun _ -> true) () in
  sim.phase <-
    Trade_anim { slot = 1; pending = [ TC.Black_fade; TC.Evolution ] };
  let evolved =
    unwrap_ok
      (run_scripted sim (fun () ->
           let steps = Live.live_game_steps ~config:fast_config () in
           steps.wait_trade_and_evolution ~allow_evolution:false))
  in
  assert_that evolved (equal_to false);
  assert_that sim.evo_b_pressed (equal_to true)

let test_rejects_wrong_slot_names _ =
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:1") ]) in
  let runner_steps : int Multi_console_run.runner_steps =
    {
      start_daemon =
        (fun ~slot:_ ~paths ->
          Ok
            {
              Daemon_process.pid = 1;
              out_file = paths.out_file;
              port = 49001;
              watch_port = None;
              claim = None;
            });
      stop_daemon = (fun _ -> ());
      run_session = (fun ~scope:_ ~slot:_ body -> body ());
    }
  in
  let dir = temp_dir () in
  let res =
    Multi_console_run.with_run ~steps:runner_steps ~dir
      ~slots:[ slot_cfg "host"; slot_cfg "joiner" ]
      (fun ctx ->
        Live.run_on_consoles ~config:fast_config ~steps:runner_steps ctx plan)
  in
  assert_that res (is_error_and_holds (contains_substring "requires slots"))

let () =
  run_test_tt_main
    ("Live_link_trade"
    >::: [
           "grid_navigation" >:: test_grid_navigation;
           "end_to_end_two_slot_trade" >:: test_end_to_end_two_slot_trade;
           "disallow_evolution_presses_b" >:: test_disallow_evolution_presses_b;
           "rejects_wrong_slot_names" >:: test_rejects_wrong_slot_names;
         ])

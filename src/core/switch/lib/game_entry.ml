module H = Home_screen
module P = Switch_presses

let ( let* ) = Result.bind
let held = Screen_graph.Held_screen.held
let wait_for = Screen_graph.Held_screen.wait_for

(* ConsoleSettings' defaults (NintendoSwitch_Settings.cpp) and how long each
   screen must hold before NintendoSwitch_GameEntry.cpp counts it. *)
type press_timings = {
  button_hold_ms : int;
  home_cooldown_ms : int;
  dpad_ms : int;
  scroll_delay_ms : int;
  settings_to_home_delay_ms : int;
}

let press =
  {
    button_hold_ms = 160;
    home_cooldown_ms = 500;
    dpad_ms = 160;
    scroll_delay_ms = 24;
    settings_to_home_delay_ms = 960;
  }

type watch_holds = { watcher_ms : float; black_ms : float }

let holds = { watcher_ms = 250.; black_ms = 100. }

type close_timings = {
  home_wait_ms : int;
  home_retries : int;
  rounds : int;
  wait_ms : int;
  delay_ms : int;
  mash_ms : int;
  popup_wait_ms : int;
  user_select_mash_ms : int;
}

let close_cfg =
  {
    home_wait_ms = 5000;
    home_retries = 10;
    rounds = 20;
    wait_ms = 10_000;
    delay_ms = 2000;
    mash_ms = 800;
    popup_wait_ms = 2000;
    user_select_mash_ms = 500;
  }

type start_timings = {
  b_until_home_ms : int;
  after_home_ms : int;
  first_a_cooldown_ms : int;
  a_cooldown_ms : int;
  state_wait_ms : int;
  settle_ms : int;
  rounds : int;
  user_lefts : int;
  online_check_ms : int;
  online_checks : int;
  server_error_retries : int;
  server_error_close_ms : int;
}

let start_cfg =
  {
    b_until_home_ms = 10_000;
    after_home_ms = 100;
    first_a_cooldown_ms = 840;
    a_cooldown_ms = 40;
    state_wait_ms = 30_000;
    settle_ms = 100;
    rounds = 10;
    user_lefts = 9;
    online_check_ms = 1000;
    online_checks = 90;
    server_error_retries = 4;
    server_error_close_ms = 3000;
  }

type screen = Close_game | Home | User_select

(* A dimmed HOME counts as HOME (deliberately: the fork has no dimmed HOME,
   and a HOME press there would resume the game). *)
let screen_of m =
  if Close_game_popup.shown m then Some Close_game
  else
    match H.read m with
    | H.Home _ | Home_dimmed -> Some Home
    | User_select -> Some User_select
    | Elsewhere -> None

(* Watches for one screen: [Some ()] while it shows. *)
let screen_is s m = if screen_of m = Some s then Some () else None

(* ensure_at_home: up to 10 tries of 5 s for HOME, HOME pressed after each. *)
let rec ensure_at_home ~log attempts =
  if attempts >= close_cfg.home_retries then Error "Unable to find Switch Home"
  else
    match
      wait_for ~timeout_ms:close_cfg.home_wait_ms
        (held holds.watcher_ms (screen_is Home))
    with
    | Some () ->
        log "Home detected.";
        Ok ()
    | None ->
        log "Unable to detect Home. Pressing Home button...";
        P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:press.button_hold_ms
          Wire.Home;
        ensure_at_home ~log (attempts + 1)

let go_home ~log =
  log "Going Home...";
  P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:0 Wire.Home;
  ensure_at_home ~log 0

(* ssf_issue_scroll(DOWN, 24ms): held 48, then 24. *)
let scroll_down () =
  P.press
    ~hold_ms:(2 * press.scroll_delay_ms)
    ~cooldown_ms:press.scroll_delay_ms Wire.Down

let reselect_and_close ~log =
  log
    "Failed to close game once. Either game is already closed, or the game is \
     not selected.";
  List.iter scroll_down [ (); (); () ];
  log "Click the Home button to ensure that current game is selected.";
  P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:press.home_cooldown_ms
    Wire.Home;
  let* () = go_home ~log in
  log "Try again to close the game.";
  P.mash Wire.X close_cfg.mash_ms;
  Ok ()

type close_state = { seen : bool; homes : int }
type 'a step = Again of 'a | Done of (unit, string) result

(* One round of close_game_from_home's loop, on the screen that held. *)
let close_step ~log st = function
  | Some Close_game ->
      log "Detected close game menu.";
      P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:close_cfg.delay_ms
        Wire.A;
      Again { st with seen = true }
  | Some Home when st.seen -> Done (Ok ())
  | Some Home when st.homes = 0 ->
      P.mash Wire.X close_cfg.mash_ms;
      Again { st with homes = 1 }
  | Some Home when st.homes = 1 -> (
      match reselect_and_close ~log with
      | Ok () -> Again { st with homes = 2 }
      | Error e -> Done (Error e))
  | Some Home ->
      log "Game was already closed.";
      Done (Ok ())
  | Some User_select ->
      log "Detected user select. (unexpected)";
      P.mash Wire.B close_cfg.user_select_mash_ms;
      Again { st with seen = true }
  | None ->
      P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:press.home_cooldown_ms
        Wire.Home;
      log
        "Failed to detect either the Home screen or the Close game menu after \
         10 seconds.";
      Again st

(* The popup can show after X's mash ends, and HOME, still on screen, would
   then read as "no popup" and be pressed, cancelling it: so after an X the
   popup alone gets [popup_wait_ms] first. Not in the fork. *)
let next_screen st =
  let popup =
    if st.homes = 0 || st.seen then None
    else
      wait_for ~timeout_ms:close_cfg.popup_wait_ms
        (held holds.watcher_ms (screen_is Close_game))
  in
  match popup with
  | Some () -> Some Close_game
  | None ->
      wait_for ~timeout_ms:close_cfg.wait_ms (held holds.watcher_ms screen_of)

(* Bounded where the fork loops on (20 rounds), ending in an error. *)
let rec close_loop ~log st round =
  if round >= close_cfg.rounds then
    Error
      (Printf.sprintf "the game did not close in %d rounds" close_cfg.rounds)
  else
    match close_step ~log st (next_screen st) with
    | Done r -> r
    | Again st -> close_loop ~log st (round + 1)

let close_game ~log ~picture color =
  Effects.with_probes
    (H.probes ~picture color @ Close_game_popup.probes ~picture)
    (fun () ->
      log "Closing game from HOME.";
      let* () = ensure_at_home ~log 0 in
      close_loop ~log { seen = false; homes = 0 } 0)

(* move_to_user: Left 9 times (one spare in case one is dropped), then Right
   to the slot (from 1; 0 stays). *)
let dpad b = P.press ~hold_ms:press.dpad_ms ~cooldown_ms:press.dpad_ms b

let move_to_user user_slot =
  if user_slot <> 0 then (
    for _ = 1 to start_cfg.user_lefts do
      dpad Wire.Left
    done;
    for _ = 2 to user_slot do
      dpad Wire.Right
    done)

let b_until_home () =
  let home = held holds.watcher_ms (screen_is Home) in
  match
    Effects.race (P.mash_presses Wire.B start_cfg.b_until_home_ms)
      ~stop:(fun m -> Option.is_some (home m))
  with
  | Stopped _ -> Ok ()
  | Finished _ -> Error "Failed to detect Home screen after 10 seconds."

let to_game_slot game_slot =
  if game_slot <> 0 then (
    P.press ~hold_ms:press.button_hold_ms
      ~cooldown_ms:(press.settings_to_home_delay_ms - press.button_hold_ms)
      Wire.Home;
    for _ = 2 to game_slot do
      dpad Wire.Right
    done)

module W = Start_screens

let press_a () =
  P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:start_cfg.a_cooldown_ms
    Wire.A

(* One round of the start's loop, on the screen that held. A system error's
   Close is highlighted (System_error_dialog reads it so): A closes it, as the
   fork's failed-to-connect step does, then HOME's A launches again. *)
let start_step ~log ~user_slot ~retries = function
  | Some W.Black -> Done (Ok ())
  | Some W.Home_again ->
      P.wait start_cfg.settle_ms;
      log "Detected home screen (again).";
      press_a ();
      Again ()
  | Some W.User_select_shown ->
      P.wait start_cfg.settle_ms;
      log "Detected user-select screen.";
      move_to_user user_slot;
      press_a ();
      Again ()
  | Some W.Online_check ->
      P.wait start_cfg.settle_ms;
      log "Detected check online.";
      P.wait start_cfg.online_check_ms;
      Again ()
  | Some W.System_error when retries >= start_cfg.server_error_retries ->
      Done (Error "A system error (server communication) is shown over HOME.")
  | Some W.System_error ->
      log
        (Printf.sprintf "Server error shown over HOME; retry %d/%d."
           (retries + 1) start_cfg.server_error_retries);
      press_a ();
      P.wait start_cfg.server_error_close_ms;
      Again ()
  | Some W.Close_question -> Done (Error After_launch_press.close_question)
  | None -> (
      log "No recognizable state after 30 seconds.";
      match go_home ~log with Ok () -> Again () | Error e -> Done (Error e))

(* Bounded where the fork loops on: 10 rounds of 30 s, and 90 online checks
   (about the fork's 2 minutes). The update menu and failed-to-connect screens
   are not read (30 s, then HOME). A system error, which the fork does not
   read, is closed and the launch retried 4 times, each with fresh bounds. The
   black is read while waiting, not during presses. *)
let rec start_loop ~log ~user_slot ~black ~retries ~round ~checks =
  let again = start_loop ~log ~user_slot ~black in
  if round >= start_cfg.rounds then Error "Failed to start game."
  else if checks >= start_cfg.online_checks then
    Error "The online license check did not clear."
  else
    let screen =
      wait_for ~timeout_ms:start_cfg.state_wait_ms (W.watch ~black)
    in
    match (start_step ~log ~user_slot ~retries screen, screen) with
    | Done r, _ -> r
    | Again (), Some W.Online_check -> again ~retries ~round ~checks:(checks + 1)
    | Again (), Some W.System_error ->
        again ~retries:(retries + 1) ~round:0 ~checks:0
    | Again (), _ -> again ~retries ~round:(round + 1) ~checks

let black_watch () =
  held holds.black_ms (fun m -> if Black_screen.shown m then Some () else None)

(* The first A, watching for the black while it runs. *)
let first_a_shows_black black =
  let a =
    Wire.press ~hold_ms:press.button_hold_ms
      ~cooldown_ms:start_cfg.first_a_cooldown_ms [ A ]
  in
  match Effects.race [ a ] ~stop:(fun m -> Option.is_some (black m)) with
  | Stopped _ -> true
  | Finished _ -> false

let start_game ~log ~picture ~game_slot ~user_slot color =
  Effects.with_probes
    (H.probes ~picture color @ Black_screen.probes ~picture @ W.probes ~picture)
    (fun () ->
      let* () = b_until_home () in
      log "Detected Home screen.";
      P.wait start_cfg.after_home_ms;
      to_game_slot game_slot;
      let black = black_watch () in
      let started =
        if first_a_shows_black black then Ok ()
        else start_loop ~log ~user_slot ~black ~retries:0 ~round:0 ~checks:0
      in
      Result.map
        (fun () -> log "Detected black screen. Game started...")
        started)

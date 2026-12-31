module H = Home_screen
module P = Switch_presses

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

type home_wait = { timeout_ms : int; retries : int }

let home_wait = { timeout_ms = 5000; retries = 10 }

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
let rec ensure_at_home_loop ~log attempts =
  if attempts >= home_wait.retries then Error "Unable to find Switch Home"
  else
    match
      wait_for ~timeout_ms:home_wait.timeout_ms
        (held holds.watcher_ms (screen_is Home))
    with
    | Some () ->
        log "Home detected.";
        Ok ()
    | None ->
        log "Unable to detect Home. Pressing Home button...";
        P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:press.button_hold_ms
          Wire.Home;
        ensure_at_home_loop ~log (attempts + 1)

let ensure_at_home ~log = ensure_at_home_loop ~log 0

let go_home ~log =
  log "Going Home...";
  P.press ~hold_ms:press.button_hold_ms ~cooldown_ms:0 Wire.Home;
  ensure_at_home ~log

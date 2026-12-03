type game_steps = {
  sleep_ms : int -> unit;
  press_a : unit -> unit;
  overworld_shown : unit -> bool;
  now_ms : unit -> int;
}

let boot_wait_ms = 10_000
let poll_wait_ms = 2_000
let timeout_ms = 60_000

let run ~log (g : game_steps) =
  let deadline = g.now_ms () + timeout_ms in
  log "SV enter_save: waiting for title screen.";
  g.sleep_ms boot_wait_ms;
  let rec loop () =
    if g.overworld_shown () then (
      log "SV enter_save: overworld loaded.";
      Ok ())
    else if g.now_ms () >= deadline then
      Error "SV enter_save: timed out waiting for overworld after title screen"
    else (
      g.press_a ();
      g.sleep_ms poll_wait_ms;
      loop ())
  in
  loop ()

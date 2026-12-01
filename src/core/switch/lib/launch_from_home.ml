type error = Not_on_home | Launch_failed of string

let home_wait_ms = 2000
let wake_release_ms = 1000

let wake_home steps ~log ~on_home =
  log "HOME not detected; pressing B once to wake a dimmed screen.";
  Menu_input.press steps Wire.B wake_release_ms;
  if Menu_input.wait_for steps ~timeout_ms:home_wait_ms on_home then Ok ()
  else Error Not_on_home

let require_home steps ~log ~on_home =
  if Menu_input.wait_for steps ~timeout_ms:home_wait_ms on_home then Ok ()
  else wake_home steps ~log ~on_home

let run steps ~log ~on_home ~launch =
  Result.bind (require_home steps ~log ~on_home) (fun () ->
      log "starting on the Switch HOME.";
      Result.map_error (fun e -> Launch_failed e) (launch ()))

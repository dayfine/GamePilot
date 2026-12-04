type timings = { boot_wait_ms : int; title_wait_ms : int }

let default_timings = { boot_wait_ms = 25_000; title_wait_ms = 22_000 }

(* Valid [min <= max] RGB range when no specific HOME tile colour is needed. *)
let no_tile : Home_screen.tile_color = { min = (0, 0, 0); max = (0, 0, 0) }
let title_a_hold_ms = 100
let title_a_cooldown_ms = 500
let ( let* ) = Result.bind

let wait_if_positive ~log label ms =
  if ms > 0 then (
    log (Printf.sprintf "Waiting %d ms (%s)." ms label);
    Switch_presses.wait ms)

let run ~log ~picture ~game_slot ?(timings = default_timings) ?(tile = no_tile)
    () =
  let* () = Game_entry.close_game ~log ~picture tile in
  let* () = Game_entry.start_game ~log ~picture ~game_slot ~user_slot:0 tile in
  wait_if_positive ~log "boot to title" timings.boot_wait_ms;
  log "Pressing A at the title screen.";
  Switch_presses.press ~hold_ms:title_a_hold_ms ~cooldown_ms:title_a_cooldown_ms
    Wire.A;
  wait_if_positive ~log "title to save" timings.title_wait_ms;
  Ok ()

type timings = { boot_wait_ms : int; title_wait_ms : int }

let default_timings = { boot_wait_ms = 25_000; title_wait_ms = 22_000 }

(* Valid [min <= max] RGB range when no specific HOME tile colour is needed. *)
let no_tile : Home_screen.tile_color = { min = (0, 0, 0); max = (0, 0, 0) }
let title_a_hold_ms = 100
let title_a_cooldown_ms = 500
let ( let* ) = Result.bind

(* How long the end check looks for HOME or the user select. *)
let verify_ms = 2000

let home_or_no_signal m =
  Home_screen.read m <> Home_screen.Elsewhere || No_signal.shown m

let not_left_home m =
  if No_signal.shown m then No_signal.message
  else
    "still on "
    ^ Home_screen.to_string (Home_screen.read m)
    ^ " after the reload's waits"

(* After the waits: HOME or the user select still on screen is an error. The
   game's own screens are not told apart: the title screen passes. *)
let verify_left_home ~log ~picture tile =
  let probes = Home_screen.probes ~picture tile @ No_signal.probes ~picture in
  Effects.with_probes probes (fun () ->
      match Effects.await ~timeout_ms:verify_ms home_or_no_signal with
      | Timeout ->
          log "Left HOME; past the title screen is not verified.";
          Ok ()
      | Holds m -> Error (not_left_home m))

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
  verify_left_home ~log ~picture tile

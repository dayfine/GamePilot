(* Port of use_sweet_scent_from_overworld, PokemonFRLG_Navigation.cpp. *)

module M = Menu_input

let max_errors = 5
let hold_ms = 200
let move_release_ms = 300
let select_release_ms = 1800
let message_release_ms = 800
let retry_mash_ms = 3000
let up_presses ~from_last = 2 + from_last
let move b = M.hold ~hold_ms ~cooldown_ms:move_release_ms b
let select_member = [ M.hold ~hold_ms ~cooldown_ms:select_release_ms Wire.A ]

let choose_sweet_scent =
  [
    move Wire.Down;
    M.hold ~hold_ms ~cooldown_ms:select_release_ms Wire.A;
    M.hold ~hold_ms ~cooldown_ms:message_release_ms Wire.A;
  ]

let rec attempt ~log ~from_last errors =
  if errors > max_errors then (
    log "Failed to use Sweet Scent more than 5 times in a row.";
    false)
  else (
    Party_actions.open_party ();
    ignore
      (Effects.submit
         (List.init (up_presses ~from_last) (fun _ -> move Wire.Up))
        : Wire.batch_done);
    match Effects.race select_member ~stop:Party_actions.member_menu with
    | Effects.Stopped _ ->
        ignore (Effects.submit choose_sweet_scent : Wire.batch_done);
        log "Used Sweet Scent.";
        true
    | Finished _ ->
        log "Failed to select Sweet Scent user.";
        M.mash Wire.B retry_mash_ms;
        attempt ~log ~from_last (errors + 1))

let use ~log ~from_last () =
  Effects.with_probes Frlg_readers.Member_menu.probes (fun () ->
      attempt ~log ~from_last 0)

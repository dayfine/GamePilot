(* Port of encounter_static_after_delay and encounter_snorlax_after_delay
   (PokemonFRLG_BlindNavigation.cpp). *)

module M = Menu_input
module T = Frlg_rng.Rng_timings

type trigger = Talk | Poke_flute

let static_menu_hold_ms = 200
let static_menu_release_ms = 300
let static_interact_release_ms = 800
let static_mash_a_ms = 1000
let snorlax_press_hold_ms = 200
let snorlax_talk_release_ms = 1300
let snorlax_flute_release_ms = 9800
let snorlax_battle_release_ms = 200

(* Open Start menu, wait the remaining in-game delay, close Start menu, talk to
   the static encounter, and mash A for 1 s to clear cry dialogue. *)
let static_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.static_fixed_duration_ms) in
  let mash_count = static_mash_a_ms / (M.tap_hold_ms + M.tap_release_ms) in
  let mash_tap =
    M.hold ~hold_ms:M.tap_hold_ms ~cooldown_ms:M.tap_release_ms Wire.A
  in
  [
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_menu_release_ms
      Wire.Start;
    Wire.Wait { wait_ms };
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_menu_release_ms
      Wire.B;
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_interact_release_ms
      Wire.A;
  ]
  @ List.init mash_count (fun _ -> mash_tap)

(* encounter_snorlax_after_delay: talk to Snorlax, YES to the Poké Flute and
   its tune, A on "woke up!" then the remaining in-game wait, and the timed A
   that starts the battle. No Start menu hold. *)
let snorlax_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.snorlax_fixed_duration_ms) in
  let press cooldown_ms =
    M.hold ~hold_ms:snorlax_press_hold_ms ~cooldown_ms Wire.A
  in
  [
    press snorlax_talk_release_ms;
    press snorlax_flute_release_ms;
    press wait_ms;
    press snorlax_battle_release_ms;
  ]

let trigger_presses = function
  | Talk -> static_presses
  | Poke_flute -> snorlax_presses

let blind_presses ~trigger t =
  Wild_rng_steps.title_presses t @ trigger_presses trigger t

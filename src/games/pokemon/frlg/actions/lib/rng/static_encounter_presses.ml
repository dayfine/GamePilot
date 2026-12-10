(* Port of the static encounter's, the Poke Flute Snorlax's and Ho-Oh's blind
   presses (PokemonFRLG_BlindNavigation.cpp). *)

module M = Menu_input
module T = Frlg_rng.Rng_timings

type trigger = Talk | Poke_flute | Walk_up

let static_menu_hold_ms = 200
let static_menu_release_ms = 300
let static_interact_release_ms = 800
let static_mash_a_ms = 1000
let snorlax_press_hold_ms = 200
let snorlax_talk_release_ms = 1300
let snorlax_flute_release_ms = 9800
let snorlax_battle_release_ms = 200

(* encounter_hooh_after_delay's walk up: held 800 ms, then 700 ms. *)
type walk_up = { hold_ms : int; release_ms : int }

let walk_up = { hold_ms = 800; release_ms = 700 }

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

(* The Poke Flute Snorlax: talk to it, YES to the Poké Flute and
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

(* Ho-Oh: no dialog and no Start menu hold, the remaining in-game wait, then a
   step up onto the coord event at (9, 12) of NavelRock_Summit. The fork tilts
   the left stick up; this holds Up on the D-pad, which walks the same and
   which mGBA has too. *)
let hooh_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.hooh_fixed_duration_ms) in
  [
    Wire.Wait { wait_ms };
    M.hold ~hold_ms:walk_up.hold_ms ~cooldown_ms:walk_up.release_ms Wire.Up;
  ]

let trigger_presses = function
  | Talk -> static_presses
  | Poke_flute -> snorlax_presses
  | Walk_up -> hooh_presses

let timing = function
  | Talk -> T.static
  | Poke_flute -> T.snorlax
  | Walk_up -> T.hooh

let press_sequence : trigger -> Frlg_rng.Press_sequence.t = function
  | Talk -> Static_talk
  | Poke_flute -> Static_poke_flute
  | Walk_up -> Static_walk_up

let blind_presses ~trigger t =
  Wild_rng_steps.title_presses t @ trigger_presses trigger t

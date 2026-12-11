(* Port of the static encounter's, the Poke Flute Snorlax's, Ho-Oh's, Mewtwo's
   and the roaming legendary's blind presses (PokemonFRLG_BlindNavigation.cpp). *)

module M = Menu_input
module T = Frlg_rng.Rng_timings

type trigger = Talk | Poke_flute | Walk_up | Talk_then_a | Give_sapphire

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

(* encounter_mewtwo_after_delay: talk to Mewtwo at once (no Start menu hold),
   its cry line up for the remaining in-game wait, then the A that starts the
   battle (pret CeruleanCave_B1F: setwildbattle comes after waitbuttonpress). *)
let mewtwo_press_hold_ms = 200
let mewtwo_battle_release_ms = 200

let mewtwo_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.mewtwo_fixed_duration_ms) in
  let press cooldown_ms =
    M.hold ~hold_ms:mewtwo_press_hold_ms ~cooldown_ms Wire.A
  in
  [ press wait_ms; press mewtwo_battle_release_ms ]

(* activate_roamer, in English: Celio's lines from the Sapphire on, each A's
   wait the fork's, the in-game wait before the A on "Thanks to you, my dream
   came true...", then the A that releases the roamer. *)
type celio_waits = { link_ms : int; line_ms : int; network_ms : int }

let celio = { link_ms = 5300; line_ms = 1300; network_ms = 3300 }
let four_lines = List.init 4 (fun _ -> celio.line_ms)

(* The Sapphire handed over, four lines, "Okay, this is good...", "I did it!",
   four lines. *)
let celio_line_waits_ms =
  (celio.link_ms :: four_lines)
  @ [ celio.network_ms; celio.link_ms ]
  @ four_lines

let roamer_release_ms = 800

let roamer_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.roamer_fixed_duration_ms) in
  let press cooldown_ms =
    M.hold ~hold_ms:snorlax_press_hold_ms ~cooldown_ms Wire.A
  in
  List.map press celio_line_waits_ms
  @ [ press wait_ms; press roamer_release_ms ]

let trigger_presses = function
  | Talk -> static_presses
  | Poke_flute -> snorlax_presses
  | Walk_up -> hooh_presses
  | Talk_then_a -> mewtwo_presses
  | Give_sapphire -> roamer_presses

let timing = function
  | Talk -> T.static
  | Poke_flute -> T.snorlax
  | Walk_up -> T.hooh
  | Talk_then_a -> T.mewtwo
  | Give_sapphire -> T.roamer

let press_sequence : trigger -> Frlg_rng.Press_sequence.t = function
  | Talk -> Static_talk
  | Poke_flute -> Static_poke_flute
  | Walk_up -> Static_walk_up
  | Talk_then_a -> Static_talk_then_a
  | Give_sapphire -> Roamer

let roaming = function
  | Give_sapphire -> true
  | Talk | Poke_flute | Walk_up | Talk_then_a -> false

let blind_presses ~trigger t =
  Wild_rng_steps.title_presses t @ trigger_presses trigger t

(* A plan names only the first four: the roamer's comes with its target. *)
let read_trigger ~where args =
  Result.bind (Json_field.string_opt ~where "trigger" args) (function
    | None | Some "talk" -> Ok Talk
    | Some "poke_flute" -> Ok Poke_flute
    | Some "walk_up" -> Ok Walk_up
    | Some "talk_then_a" -> Ok Talk_then_a
    | Some other ->
        Json_field.error
          "%strigger is %s, not talk, poke_flute, walk_up or talk_then_a" where
          other)

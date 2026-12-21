module M = Menu_input
module T = Frlg_rng.Rng_timings

type t =
  | Prize_counter
  | Dojo_ball
  | Fossil_scientist
  | Eevee_ball
  | Lapras_gift
  | Starter_ball
  | Egg_gentleman

let names =
  [
    (Prize_counter, "prize_counter");
    (Dojo_ball, "dojo_ball");
    (Fossil_scientist, "fossil_scientist");
    (Eevee_ball, "eevee_ball");
    (Lapras_gift, "lapras_gift");
    (Starter_ball, "starter_ball");
    (Egg_gentleman, "egg_gentleman");
  ]

let to_string d = List.assoc d names

let of_string s =
  List.find_map (fun (d, n) -> if n = s then Some d else None) names

(* The Game Corner's (PokemonFRLG_BlindNavigation.cpp): the dialog presses'
   200 ms hold and 1300 ms release, and the prize list's padded 5-slot
   navigation (100/300 ms per Down, 400 ms for each slot left). *)
let tap_hold_ms = 200
let dialog_cooldown_ms = 1300
let nav_hold_ms = 100
let nav_release_ms = 300
let nav_slot_ms = 400

(* GamePilot's own: a long "Previously on your quest" recap can eat the talk's
   A right after the recap's B, so the talk waits this long, taken from the
   wait before the claim's A. *)
let recap_lead_ms = 5000

(* One gift's presses as PokemonFRLG_BlindNavigation.cpp has them: the A
   presses before the one whose release is the wait, whether that wait follows
   an A (a talk) or stands alone (Eevee's), the timed A's release, the B mash
   that declines the nickname, and the sequence's fixed duration (the 4000 ms
   of loading the save and the recap, the dialog presses and the timed A's
   200 ms hold; the Game Corner's 8200 ms is the C++'s, 1000 ms short of its
   presses). *)
type shape = {
  dialog_presses : int;
  waits_on_a : bool;
  final_release_ms : int;
  mash_ms : int;
  fixed_duration_ms : int;
  min_wait_ms : int;
  lead_ms : int;
}

let prize_shape =
  {
    dialog_presses = 2;
    waits_on_a = true;
    final_release_ms = 2800;
    mash_ms = 2000;
    fixed_duration_ms = T.gift_fixed_duration_ms;
    min_wait_ms = T.gift_min_wait_ms;
    lead_ms = recap_lead_ms;
  }

let dojo_shape =
  {
    prize_shape with
    dialog_presses = 0;
    final_release_ms = 1800;
    fixed_duration_ms = 4200;
  }

let fossil_shape =
  { prize_shape with dialog_presses = 1; fixed_duration_ms = 5700 }

let lapras_shape =
  {
    prize_shape with
    final_release_ms = 3800;
    mash_ms = 7500;
    fixed_duration_ms = 7200;
  }

let eevee_shape =
  {
    dojo_shape with
    waits_on_a = false;
    final_release_ms = 3800;
    fixed_duration_ms = 4000;
    min_wait_ms = 0;
  }

(* The starter ball's (PokemonFRLG_BlindNavigation.cpp): two A presses, the
   wait on "...really quite energetic!", the timed A released 5800 ms, then B
   2500 ms past the nickname and 5000 ms past the rival's choice. A new save's
   recap can end in a white fade that eats a talk 5 s in (LeafGreen on the
   Switch): the talk waits 7 s. *)
let starter_shape =
  {
    prize_shape with
    lead_ms = 7000;
    final_release_ms = 5800;
    mash_ms = 7500;
    fixed_duration_ms = 7200;
  }

(* GamePilot's own, from the Lapras employee's: talk, five pages
   (FiveIsland_WaterLabyrinth's two msgboxes, three pages each, the first
   closed by an A), the wait on "Please, I'd like you to have this.", and the
   timed A that closes it; then the egg's fanfare and "received an EGG" (no
   nickname for an egg) and his "I'm glad I met someone like you" mashed with
   B. 4000 + 5 x 1500 + 200 = 11700 ms fixed. *)
let egg_gentleman_dialog_presses = 5

let egg_shape =
  {
    lapras_shape with
    dialog_presses = egg_gentleman_dialog_presses;
    fixed_duration_ms =
      lapras_shape.fixed_duration_ms
      + (egg_gentleman_dialog_presses - lapras_shape.dialog_presses)
        * (tap_hold_ms + dialog_cooldown_ms);
  }

let shape_of = function
  | Prize_counter -> prize_shape
  | Dojo_ball -> dojo_shape
  | Fossil_scientist -> fossil_shape
  | Eevee_ball -> eevee_shape
  | Lapras_gift -> lapras_shape
  | Starter_ball -> starter_shape
  | Egg_gentleman -> egg_shape

let is_egg = function
  | Egg_gentleman -> true
  | Prize_counter | Dojo_ball | Fossil_scientist | Eevee_ball | Lapras_gift
  | Starter_ball ->
      false

let fixed_duration_ms d = (shape_of d).fixed_duration_ms
let min_wait_ms d = (shape_of d).min_wait_ms
let mash_ms d = (shape_of d).mash_ms

let timing = function
  | Prize_counter -> T.gift
  | d ->
      T.gift_sequence ~fixed_duration_ms:(fixed_duration_ms d)
        ~min_wait_ms:(min_wait_ms d) ~label:(to_string d)

let tap ~cooldown_ms = M.hold ~hold_ms:tap_hold_ms ~cooldown_ms Wire.A

(* The in-game wait left after the fixed presses, and the part of it the
   recap's lead takes: never the last [min_wait_ms], which the dialog needs to
   print before the timed A. *)
let lead_and_wait ~(shape : shape) (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - shape.fixed_duration_ms) in
  let lead_ms =
    if shape.waits_on_a then
      min shape.lead_ms (max 0 (wait_ms - shape.min_wait_ms))
    else 0
  in
  (lead_ms, wait_ms - lead_ms)

let prize_presses ~prize_row (t : T.t) =
  let shape = shape_of Prize_counter in
  let down = M.hold ~hold_ms:nav_hold_ms ~cooldown_ms:nav_release_ms in
  let downs = List.init prize_row (fun _ -> down Wire.Down) in
  let pad_slots = max 0 (Game_corner.prize_slots - prize_row) in
  let pads =
    List.init pad_slots (fun _ -> Wire.Wait { wait_ms = nav_slot_ms })
  in
  let lead_ms, wait_ms = lead_and_wait ~shape t in
  [
    Wire.Wait { wait_ms = lead_ms };
    tap ~cooldown_ms:dialog_cooldown_ms;
    tap ~cooldown_ms:dialog_cooldown_ms;
  ]
  @ downs @ pads
  @ [ tap ~cooldown_ms:wait_ms; tap ~cooldown_ms:shape.final_release_ms ]

let talk_presses d (t : T.t) =
  let shape = shape_of d in
  let lead_ms, wait_ms = lead_and_wait ~shape t in
  let lead = if lead_ms > 0 then [ Wire.Wait { wait_ms = lead_ms } ] else [] in
  let dialog =
    List.init shape.dialog_presses (fun _ ->
        tap ~cooldown_ms:dialog_cooldown_ms)
  in
  let wait =
    if shape.waits_on_a then tap ~cooldown_ms:wait_ms else Wire.Wait { wait_ms }
  in
  lead @ dialog @ [ wait; tap ~cooldown_ms:shape.final_release_ms ]

let presses d ~prize_row t =
  match d with
  | Prize_counter -> prize_presses ~prize_row t
  | _ -> talk_presses d t

let press_sequence : t -> Frlg_rng.Switch_rng_calibration.press_sequence =
  function
  | Prize_counter -> Gift
  | Dojo_ball -> Gift_dojo
  | Fossil_scientist -> Gift_fossil
  | Eevee_ball -> Gift_eevee
  | Lapras_gift -> Gift_lapras
  | Starter_ball -> Gift_starter
  | Egg_gentleman -> Gift_egg

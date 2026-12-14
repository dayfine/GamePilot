(* Port of the Day Care egg presses of PokemonFRLG_BlindNavigation.cpp and
   the egg's hatch ride of PokemonFRLG_RngNavigation.cpp. *)

module M = Menu_input
module T = Frlg_rng.Rng_timings

(* The fork's holds and releases, in ms. *)
type waits = {
  hold : int;
  step_release : int;
  menu_release : int;
  line_release : int;
  last_line_release : int;
  yes_release : int;
  turn_hold : int;
  turn_release : int;
}

let w =
  {
    hold = 200;
    step_release = 800;
    menu_release = 300;
    line_release = 1300;
    last_line_release = 800;
    yes_release = 2800;
    turn_hold = 60;
    turn_release = 440;
  }

let man_lines = 5
let pickup_mash_ms = 2500

let held_presses (t : T.t) =
  [
    Wire.Wait
      { wait_ms = max 0 (t.ingame_delay_ms - T.egg_held_fixed_duration_ms) };
    M.hold ~hold_ms:w.hold ~cooldown_ms:w.step_release Wire.Left;
  ]

(* The fork's walk out of a building holds down until the fade; this lets go after 1 s, before
   the fade-in, so the door's own step out leaves the player below it. Then
   2.5 s for the fade-in and that step: a walk sent sooner is dropped, and its
   last turn north takes the player back in. *)
let leave_hold_ms = 1000
let leave_settle_ms = 2500

let leave_day_care =
  [ M.hold ~hold_ms:leave_hold_ms ~cooldown_ms:leave_settle_ms Wire.Down ]

(* The fork's mashes after the Max Repel is picked: A through "used the
   MAX REPEL", then B out of the bag and the start menu to the overworld. *)
let repel_use_mash_ms = 3000
let repel_close_mash_ms = 5000

let close_after_repel () =
  M.mash Wire.A repel_use_mash_ms;
  M.mash Wire.B repel_close_mash_ms

(* The Day Care step walk: down to the south wall, to the southeast corner, then back
   and forth until the Max Repel's "wore off" box, and four steps left. *)
type pace = { down : int; right : int; each_way : int; rounds : int }

let pace = { down = 930; right = 2500; each_way = 2700; rounds = 20 }
let corner_release = 570
let pace_release = 300
let first_step_hold = 200
let tap_step_hold = 30
let step_wait = 720
let dismiss_ms = 1000

let to_corner =
  [
    M.hold ~hold_ms:pace.down ~cooldown_ms:corner_release Wire.Down;
    M.hold ~hold_ms:pace.right ~cooldown_ms:pace_release Wire.Right;
  ]

let pacing =
  let way = M.hold ~hold_ms:pace.each_way ~cooldown_ms:pace_release in
  M.hold ~hold_ms:w.hold ~cooldown_ms:dismiss_ms Wire.A
  :: List.concat
       (List.init pace.rounds (fun _ -> [ way Wire.Left; way Wire.Right ]))

let last_steps =
  M.hold ~hold_ms:first_step_hold ~cooldown_ms:step_wait Wire.Left
  :: List.init 3 (fun _ ->
         M.hold ~hold_ms:tap_step_hold ~cooldown_ms:step_wait Wire.Left)

let daycare_steps ~log () =
  log "Taking 250 steps...";
  ignore (Effects.submit to_corner : Wire.batch_done);
  let raced =
    Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
        Effects.race pacing ~stop:Frlg_readers.Dialog.dialog_up)
  in
  match raced with
  | Effects.Finished _ ->
      log "daycare_steps: no Max Repel dialogue box detected.";
      false
  | Stopped _ ->
      log "Max Repel wore off. Taking 4 more steps...";
      M.mash Wire.B dismiss_ms;
      ignore (Effects.submit last_steps : Wire.batch_done);
      log "254 steps taken.";
      true

(* Four lines at 1300 ms, the fifth at 800 ms. *)
let line_presses =
  List.init man_lines (fun i ->
      let cooldown_ms =
        if i = man_lines - 1 then w.last_line_release else w.line_release
      in
      M.hold ~hold_ms:w.hold ~cooldown_ms Wire.A)

let pickup_presses (t : T.t) =
  let menu = M.hold ~hold_ms:w.hold ~cooldown_ms:w.menu_release in
  [
    menu Wire.Start;
    Wire.Wait
      { wait_ms = max 0 (t.ingame_delay_ms - T.egg_pickup_fixed_duration_ms) };
    menu Wire.B;
  ]
  @ line_presses
  @ [ M.hold ~hold_ms:w.hold ~cooldown_ms:w.yes_release Wire.A ]

(* The hatch ride, in ms: left 1000 then 500 still, then 1700 each
   way with 30 between, 45 minutes at most, and 15 s of B after. *)
type ride = {
  lead : int;
  lead_release : int;
  each_way : int;
  between : int;
  per_batch : int;
  limit_ms : float;
  mash : int;
}

let ride =
  {
    lead = 1000;
    lead_release = 500;
    each_way = 1700;
    between = 30;
    per_batch = 20;
    limit_ms = 2_700_000.;
    mash = 15000;
  }

(* Minus (Select here) for the bike, the lead left, and a turn right. *)
let bike_lead =
  [
    M.hold ~hold_ms:w.hold ~cooldown_ms:w.step_release Wire.Select;
    M.hold ~hold_ms:ride.lead ~cooldown_ms:ride.lead_release Wire.Left;
    M.hold ~hold_ms:w.turn_hold ~cooldown_ms:w.turn_release Wire.Right;
  ]

let rides =
  let way = M.hold ~hold_ms:ride.each_way ~cooldown_ms:ride.between in
  List.concat
    (List.init ride.per_batch (fun _ -> [ way Wire.Right; way Wire.Left ]))

let ride_until_dialog () =
  let start = Effects.now () in
  let rec loop () =
    if Effects.now () -. start > ride.limit_ms then false
    else
      match Effects.race rides ~stop:Frlg_readers.Dialog.dialog_up with
      | Effects.Stopped _ -> true
      | Finished _ -> loop ()
  in
  loop ()

let hatch ~log () =
  ignore (Effects.submit bike_lead : Wire.batch_done);
  log "Hatching Day Care egg...";
  let hatched =
    Effects.with_probes Frlg_readers.Dialog.probes ride_until_dialog
  in
  if hatched then M.mash Wire.B ride.mash
  else log "Day Care egg: no hatch within 45 minutes.";
  hatched

(* Port of the Day Care egg presses of PokemonFRLG_BlindNavigation.cpp and
   the egg's hatch of PokemonFRLG_RngNavigation.cpp. *)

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

(* The fork's step left is a step down here, from (4, 6) facing north: the
   turn first, then the step onto the mat. No release: {!leave_pokecenter}
   holds Down on at once. *)
let held_presses (t : T.t) =
  [
    Wire.Wait
      { wait_ms = max 0 (t.ingame_delay_ms - T.egg_held_fixed_duration_ms) };
    M.hold ~hold_ms:w.hold ~cooldown_ms:0 Wire.Down;
  ]

let leave_pokecenter ~log () =
  Effects.with_probes Frlg_readers.Screen_facts.probes
    (Building_exit.leave ~log ~place:"the Day Care")

(* {!Building_exit} holds Down until the fade; this lets go after 1 s, before
   the fade-in, so the door's own step out leaves the player below it. Then
   2.5 s for the fade-in and that step: a walk sent sooner is dropped, and its
   last turn north takes the player back in. *)
let leave_hold_ms = 1000
let leave_settle_ms = 2500

let leave_day_care =
  [ M.hold ~hold_ms:leave_hold_ms ~cooldown_ms:leave_settle_ms Wire.Down ]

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

(* The fork's hatch rides, in ms: left 1000 then 500 still, then 1700 each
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

(* The fork's untimed pickup: B for the save's box (the fork's 5 s, until it
   is gone), then
   the talk and YES as the timed pickup's, and B through the man's lines. *)
let clear_box_mash_ms = 2000

let untimed_pickup ~log () =
  log "Picking up egg...";
  M.mash Wire.B clear_box_mash_ms;
  ignore
    (Effects.submit
       (line_presses
       @ [ M.hold ~hold_ms:w.hold ~cooldown_ms:w.yes_release Wire.A ])
      : Wire.batch_done);
  M.mash Wire.B pickup_mash_ms;
  M.settle_back ~label:"egg rng untimed pickup" ~log

(* Port of the Day Care egg presses of PokemonFRLG_BlindNavigation.cpp and
   hatch_daycare_egg of PokemonFRLG_RngNavigation.cpp. *)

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

(* enter_leave_pokecenter: Down held up to 10 s until black, B for 1 s and
   again on a miss, up to six tries; then 2.5 s. *)
type leave_waits = {
  down_ms : int;
  retry_mash_ms : int;
  tries : int;
  after_ms : int;
}

let leave =
  { down_ms = 10000; retry_mash_ms = 1000; tries = 6; after_ms = 2500 }

let down_until_black () =
  Effects.race
    [ M.hold ~hold_ms:leave.down_ms ~cooldown_ms:0 Wire.Down ]
    ~stop:Frlg_overworld.Warp_wait.faded

let rec leave_tries ~log n =
  if n >= leave.tries then false
  else
    match down_until_black () with
    | Effects.Stopped _ ->
        ignore (Effects.await ~timeout_ms:leave.after_ms (fun _ -> false));
        log "Exited the Day Care.";
        true
    | Finished _ ->
        log "Failed to exit the Day Care.";
        M.mash Wire.B leave.retry_mash_ms;
        leave_tries ~log (n + 1)

let leave_pokecenter ~log () =
  Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
      leave_tries ~log 0)

(* leave_pokecenter holds down until the fade; this lets go after 1 s, before
   the fade-in, so the door's own step out leaves the player below it. Then
   2.5 s for the fade-in and that step: a walk sent sooner is dropped, and its
   last turn north takes the player back in. *)
let leave_hold_ms = 1000
let leave_settle_ms = 2500

let leave_day_care =
  [ M.hold ~hold_ms:leave_hold_ms ~cooldown_ms:leave_settle_ms Wire.Down ]

(* use_max_repel's mashes after the Max Repel is picked: A through "used the
   MAX REPEL", then B out of the bag and the start menu to the overworld. *)
let repel_use_mash_ms = 3000
let repel_close_mash_ms = 5000

let close_after_repel () =
  M.mash Wire.A repel_use_mash_ms;
  M.mash Wire.B repel_close_mash_ms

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

(* hatch_daycare_egg's rides, in ms: left 1000 then 500 still, then 1700 each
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

(* egg_pickup: B for the save's box (the fork's 5 s, until it is gone), then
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

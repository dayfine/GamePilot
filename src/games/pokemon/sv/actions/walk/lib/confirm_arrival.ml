module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind
let hold_ms = 2_000
let search_px = 60.0
let tries = 3

let unconfirmed ~name (w : Leg.waypoint) =
  Engine_run.Failure.cause "waypoint_unconfirmed"
    (Printf.sprintf
       "SV %s: unconfirmed at %s: neither the map check nor two agreeing \
        minimap reads put the player anywhere in %d tries."
       name w.name tries)

let verdict physics (w : Leg.waypoint) p : Arrival_check.verdict =
  if Walk_reads.distance p w.pin <= Arrival_check.radius physics w then
    Confirmed (Some p)
  else Elsewhere p

(* The map check first; when it does not read, two agreeing minimap reads. *)
let standing_read (steps : Walk_reads.game_steps) (w : Leg.waypoint) =
  let* on_map =
    Walk_reads.map_check steps ~around:(w.pin, search_px)
      ~fallback:"reading the minimap twice"
  in
  match on_map with
  | Some _ -> Ok on_map
  | None -> Walk_reads.agreed_read steps ~last:(Some w.pin)

let check (steps : Walk_reads.game_steps) physics ~name (w : Leg.waypoint) =
  steps.log
    (Printf.sprintf "%s is a confirm waypoint: checking on the map." w.name);
  let rec go left =
    if left = 0 then Error (unconfirmed ~name w)
    else
      let* read = standing_read steps w in
      match read with
      | Some p -> Ok (verdict physics w p)
      | None -> go (left - 1)
  in
  go tries

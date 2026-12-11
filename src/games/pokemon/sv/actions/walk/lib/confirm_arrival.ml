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

let log_on_minimap (steps : Walk_reads.game_steps) (w : Leg.waypoint) p =
  steps.log
    (Printf.sprintf
       "two minimap reads agree at %s, inside %s's radius: confirmed without \
        the map."
       (Walk_reads.point_text (Some p))
       w.name)

(* An arrival on an estimate, no pair, or a pair outside the radius takes one
   map check and goes on from its read; when the map does not read, two
   agreeing minimap reads stand instead. After [tries] rounds with neither,
   the walk fails [waypoint_unconfirmed].

   An arrival on a read (one the hold's dead reckoning passed, or the map's):
   two more agreeing minimap reads inside the radius confirm it without the
   map. A pair outside the radius, or none, goes to the map. *)
let on_minimap (steps : Walk_reads.game_steps) physics (w : Leg.waypoint)
    ~reckoned =
  if reckoned > 0 then Ok None
  else
    let* pair = Walk_reads.agreed_read steps ~last:(Some w.pin) in
    match pair with
    | Some p when Walk_reads.distance p w.pin <= Arrival_check.radius physics w
      ->
        log_on_minimap steps w p;
        Ok (Some p)
    | _ -> Ok None

let on_map (steps : Walk_reads.game_steps) physics ~name (w : Leg.waypoint) =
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

let check (steps : Walk_reads.game_steps) physics ~name (w : Leg.waypoint)
    ~reckoned =
  let* agreed = on_minimap steps physics w ~reckoned in
  match agreed with
  | Some p -> Ok (Arrival_check.Confirmed (Some p))
  | None -> on_map steps physics ~name w

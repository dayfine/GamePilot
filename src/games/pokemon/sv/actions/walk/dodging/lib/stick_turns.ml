module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

type turn_cfg = {
  min_turn_ms : float;
  min_turn_change_deg : float;
  corridor_turn_change_deg : float;
  still : float;
  flee_change_deg : float;
}

(* Hold a turn >= 500 ms and require >= 15 deg change (or >= 5 deg while
   corridor-centering, or return to 0) so flickering sightings do not
   cancel/resend stick batches and cause pauses. *)
let tcfg =
  {
    min_turn_ms = 500.;
    min_turn_change_deg = 15.;
    corridor_turn_change_deg = 5.;
    still = 0.2;
    flee_change_deg = 5.;
  }

let still = tcfg.still
let pushed (x, y) = Float.hypot x y >= still

let is_another ~centring ~deg want =
  let least =
    if centring then tcfg.corridor_turn_change_deg else tcfg.min_turn_change_deg
  in
  (want = 0. && deg <> 0.) || Float.abs (want -. deg) >= least

let flees_at_once ~was_fleeing ~deg want =
  let reversed = was_fleeing && deg *. want < 0. in
  (not reversed) && Float.abs (want -. deg) >= tcfg.flee_change_deg

(* The daemon limits x and y each to 1, so a stick a little longer than 1 is
   taken between the axes and refused once turned onto one. The game runs no
   faster on it. *)
let shortened (x, y) =
  let long = Float.hypot x y in
  if long > 1. then (x /. long, y /. long) else (x, y)

let turned_move deg (m : Walk.stick_move) =
  if deg = 0. then m
  else
    let x, y = shortened (Sv_avoid.Line_place.turned deg (m.x, m.y)) in
    { m with x; y }

let turned_moves deg = List.map (turned_move deg)

let presses deg rest =
  Input.stick_move_presses ~release_ms:0 (turned_moves deg rest)

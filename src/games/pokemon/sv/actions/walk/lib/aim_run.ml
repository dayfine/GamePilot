module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = { aim : Aim_leg.game_steps; ride : Steer_ride.game_steps }

type ending =
  | Rode of { last : Leg.waypoint; from : Leg.point }
  | Cut of {
      at : Leg.point;
      prev : Leg.point;
      left : Leg.waypoint list;
      interrupt : Sv_actions.Walk_interrupt.t;
    }

type leg = {
  point : Leg.waypoint;
  start : Leg.point;
  heading : float;
  hold_ms : int;
}

let leg physics ~from (p : Leg.waypoint) =
  let px = Walk_reads.distance from p.pin in
  {
    point = p;
    start = from;
    heading = Leg.bearing from p.pin;
    hold_ms = Aim_leg.hold_ms physics ~px;
  }

(* Each leg runs from the pin before it, the first from [from]. *)
let rec legs physics ~from = function
  | [] -> []
  | (p : Leg.waypoint) :: rest ->
      leg physics ~from p :: legs physics ~from:p.pin rest

let points legs = List.map (fun l -> l.point) legs

(* Where a hold cut after [held_ms] left the ride: on the first leg it did not
   hold in full, else at the last one's end. *)
let rec cut physics ~prev l rest ~held_ms ~interrupt =
  match rest with
  | next :: more when held_ms >= l.hold_ms ->
      let held_ms = held_ms - l.hold_ms in
      cut physics ~prev:l.point.pin next more ~held_ms ~interrupt
  | _ ->
      let heading = l.heading in
      let at =
        Dead_reckoning.reckon physics l.start ~heading ~hold_ms:held_ms
      in
      Cut { at; prev; left = points (l :: rest); interrupt }

let log steps ~from first all =
  let names = List.map (fun l -> l.point.name) all in
  let holds = List.map (fun l -> string_of_int l.hold_ms) all in
  steps.aim.reads.log
    (Printf.sprintf "%s aim run from %s, heading %.1f, holds %s ms."
       (String.concat "+" names)
       (Walk_reads.point_text (Some from))
       first.heading (String.concat "+" holds))

(* The stick's angle on each leg is its heading off the first leg's, which
   the camera faces. *)
let stick first l : Aim_chain.leg =
  { stick_deg = l.heading -. first.heading; hold_ms = l.hold_ms }

let hold steps ~dash first all =
  let* () = steps.aim.face ~heading_deg:first.heading in
  Aim_chain.ride steps.ride ~dash (List.map (stick first) all)

let ride steps physics ~dash ~prev ~from (first_point : Leg.waypoint)
    more_points =
  let first = leg physics ~from first_point in
  let more = legs physics ~from:first_point.pin more_points in
  let all = first :: more in
  log steps ~from first all;
  let* held_ms = hold steps ~dash first all in
  (* A battle can start as the hold ends: the screen is looked at before the
     caller opens the map. *)
  let* interrupt = steps.aim.check_interrupt () in
  let total = List.fold_left (fun t l -> t + l.hold_ms) 0 all in
  match interrupt with
  | Continue when held_ms >= total ->
      let last = List.fold_left (fun _ l -> l) first more in
      Ok (Rode { last = last.point; from = last.start })
  | _ -> Ok (cut physics ~prev first more ~held_ms ~interrupt)

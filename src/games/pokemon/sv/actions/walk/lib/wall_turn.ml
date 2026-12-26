type t = {
  stall : Visual_stall.t;
  turn : Turn_from_wall.t;
  bands : Visual_stall.bands;
  asked_ms : float;
  ended_ms : float;
  stands_since : float option;
}

let start =
  {
    stall = Visual_stall.create ();
    turn = Turn_from_wall.start;
    bands = Visual_stall.unread;
    asked_ms = Float.neg_infinity;
    ended_ms = Float.neg_infinity;
    stands_since = None;
  }

let deg t = Turn_from_wall.turned_deg t.turn
let stands_since t = t.stands_since
let turning t = deg t <> 0.

(* A walk is asked on every picture of the overworld. After a longer time
   without one (a battle's opening, a scene, a dialog) nothing counts from
   before it. *)
let longest_unasked_ms = 500.

let since_when ~t_ms (steering : Turn_from_wall.steering) :
    Visual_stall.verdict -> float option = function
  | Stalled ms when steering = Own -> Some (t_ms -. float_of_int ms)
  | Stalled _ | Moving -> None

let look t ~t_ms steering bands =
  let before =
    if t_ms -. t.asked_ms > longest_unasked_ms then
      { start with ended_ms = t.ended_ms }
    else t
  in
  let stall, verdict = Visual_stall.judge before.stall ~t_ms bands in
  let turn = Turn_from_wall.look before.turn ~t_ms steering verdict in
  let stands_since = since_when ~t_ms steering verdict in
  let now = { before with stall; turn; bands; asked_ms = t_ms; stands_since } in
  if turning t && not (turning now) then { now with ended_ms = t_ms } else now

let turned_since t ~known_ms = turning t || t.ended_ms > known_ms

let on_new_line t ~turn =
  { t with turn = Turn_from_wall.on_new_line t.turn ~turn }

let text t =
  let deg = deg t in
  Printf.sprintf "blocked (%s), turning from it to the %s at"
    (Visual_stall.text t.bands)
    (if deg < 0. then "left" else "right")

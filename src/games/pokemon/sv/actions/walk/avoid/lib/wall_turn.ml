type t = {
  stall : Visual_stall.t;
  turn : Turn_from_wall.t;
  bands : Visual_stall.bands;
  asked_ms : float;
  stands_since : float option;
}

let start =
  {
    stall = Visual_stall.create ();
    turn = Turn_from_wall.start;
    bands = Visual_stall.unread;
    asked_ms = Float.neg_infinity;
    stands_since = None;
  }

let deg t ~restarted = Turn_from_wall.turned_deg t.turn ~restarted
let stands_since t = t.stands_since
let turning t = Option.is_some (deg t ~restarted:0.)

(* The caller must ask on every picture of the overworld: after a longer time
   without one, taken for a battle's opening, a scene or a dialog, nothing
   counts from before it. *)
let longest_unasked_ms = 500.

(* A dodge that has just let go may have led along the rock: the player is held
   to have stood only once the walk's own sticks have found the wall too. *)
let since_when ~t_ms turn : Visual_stall.verdict -> float option = function
  | Stalled ms
    when Option.is_some (Turn_from_wall.turned_deg turn ~restarted:0.) ->
      Some (t_ms -. float_of_int ms)
  | Stalled _ | Moving -> None

let look t beside ~restarted ~t_ms ~camera_turns steering bands =
  let before = if t_ms -. t.asked_ms > longest_unasked_ms then start else t in
  let stall, verdict =
    Visual_stall.judge before.stall ~t_ms ~camera_turns bands
  in
  let turn =
    Turn_from_wall.look before.turn beside ~restarted ~t_ms steering verdict
  in
  let stands_since = since_when ~t_ms turn verdict in
  { stall; turn; bands; asked_ms = t_ms; stands_since }

let text t ~deg =
  Printf.sprintf "blocked (%s), turning from it to the %s at"
    (Visual_stall.text t.bands)
    (if deg < 0. then "left" else "right")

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

(* A turn can begin on the first frame after a dodge: ground locked in the dodge
   counts, so the time can lie in it or before it. *)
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
  let stall =
    if not (Turn_from_wall.same_turn before.turn turn) then
      Visual_stall.count_anew stall
    else
      match (steering : Turn_from_wall.steering) with
      | Dodge -> Visual_stall.only_locked stall
      | Elsewhere -> Visual_stall.count_anew stall
      | Own -> stall
  in
  { stall; turn; bands; asked_ms = t_ms; stands_since }

(* Turned further than this it runs straight back, to neither side. *)
let straight_back_deg = 179.

let text t ~deg =
  Printf.sprintf "blocked (%s), turning %s at"
    (Visual_stall.text t.bands)
    (if Float.abs deg > straight_back_deg then "straight back"
     else if deg < 0. then "from it to the left"
     else "from it to the right")

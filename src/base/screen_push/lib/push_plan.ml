type target = { centre : Screen_point.t; radius : float }
type kind = Approach | Sidestep | Behind | Align | Push

let kind_name = function
  | Approach -> "approach"
  | Sidestep -> "sidestep"
  | Behind -> "behind"
  | Align -> "align"
  | Push -> "push"

type move = { kind : kind; heading_deg : float; hold_ms : int; settle_ms : int }
type sidestep_to = Away | Heading of float
type approach = Straight | In_line

type t = {
  clearance_px : float;
  sidestep_back_px : float;
  sidestep_side_px : float;
  approach_inclusive : bool;
  behind_slack_px : float;
  aligned_px : float;
  far_px : float;
  ms_per_px : float;
  shortest_ms : int;
  longest_ms : int;
  sidestep_ms : int;
  push_ms : int;
  settle_ms : int;
  push_settle_ms : int;
  sidestep_to : sidestep_to;
  approach : approach;
}

let hold_for t px =
  let held = int_of_float (px *. t.ms_per_px) in
  max t.shortest_ms (min t.longest_ms held)

let quarter_turn = 90.
let half_turn = 180.
let full_turn = 360.

let turn h d =
  let h = Float.rem (h +. d) full_turn in
  if h < 0. then h +. full_turn else h

(* The goal's unit vector on screen, exact on the four screen axes. *)
let forward h : Screen_point.t =
  match turn h 0. with
  | 0. -> { x = 0.; y = -1. }
  | 90. -> { x = 1.; y = 0. }
  | 180. -> { x = 0.; y = 1. }
  | 270. -> { x = -1.; y = 0. }
  | h ->
      let r = h *. Float.pi /. half_turn in
      { x = Float.sin r; y = -.Float.cos r }

let dot (a : Screen_point.t) (b : Screen_point.t) = (a.x *. b.x) +. (a.y *. b.y)

let minus (a : Screen_point.t) (b : Screen_point.t) : Screen_point.t =
  { x = a.x -. b.x; y = a.y -. b.y }

let hold t kind heading_deg hold_ms =
  { kind; heading_deg; hold_ms; settle_ms = t.settle_ms }

(* Straight toward the spot, clockwise from screen up, if it is far. *)
let approach t ~(player : Screen_point.t) (spot : Screen_point.t) =
  let dx = spot.x -. player.x and dy = spot.y -. player.y in
  let d = Float.hypot dx dy in
  if d <= t.far_px then None
  else
    let deg = Float.atan2 dx (-.dy) *. half_turn /. Float.pi in
    let deg = Float.round (if deg < 0. then deg +. full_turn else deg) in
    Some (hold t Approach deg (hold_for t d))

(* The player's place relative to the target in the goal's frame: [back] how
   far behind its centre, [side] how far the target lies to the player's
   right. *)
type frame = { back : float; side : float; spot : Screen_point.t }

let frame ~heading_deg ~player (target : target) ~clearance_px =
  let f = forward heading_deg in
  let right = forward (turn heading_deg quarter_turn) in
  let reach = target.radius +. clearance_px in
  let spot : Screen_point.t =
    {
      x = target.centre.x -. (f.x *. reach);
      y = target.centre.y -. (f.y *. reach);
    }
  in
  {
    back = -.dot (minus player target.centre) f;
    side = dot (minus target.centre player) right;
    spot;
  }

let sidestep t ~heading_deg fr =
  let deg =
    match t.sidestep_to with
    | Heading h -> h
    | Away ->
        turn heading_deg
          (if fr.side <= 0. then quarter_turn else -.quarter_turn)
  in
  hold t Sidestep deg t.sidestep_ms

let clear_to_approach t (target : target) fr =
  let edge = target.radius +. t.sidestep_back_px in
  if t.approach_inclusive then fr.back >= edge else fr.back > edge

(* Once in line, straight along the goal while the spot behind is far. *)
let in_line t ~heading_deg (target : target) fr =
  let short = fr.back -. (target.radius +. t.clearance_px) in
  if Float.abs fr.side > t.aligned_px || short <= t.far_px then None
  else Some (hold t Approach heading_deg (hold_for t short))

let near t ~heading_deg (target : target) fr =
  let reach = target.radius +. t.clearance_px in
  if fr.back < reach -. t.behind_slack_px then
    hold t Behind (turn heading_deg half_turn) (hold_for t (reach -. fr.back))
  else if Float.abs fr.side > t.aligned_px then
    hold t Align
      (turn heading_deg (if fr.side > 0. then quarter_turn else -.quarter_turn))
      (hold_for t (Float.abs fr.side))
  else
    {
      kind = Push;
      heading_deg;
      hold_ms = t.push_ms;
      settle_ms = t.push_settle_ms;
    }

let next t ~heading_deg ~player target =
  let fr = frame ~heading_deg ~player target ~clearance_px:t.clearance_px in
  let in_way =
    fr.back < target.radius +. t.sidestep_back_px
    && Float.abs fr.side < target.radius +. t.sidestep_side_px
  in
  let far =
    match t.approach with
    | _ when not (clear_to_approach t target fr) -> None
    | Straight -> approach t ~player fr.spot
    | In_line -> in_line t ~heading_deg target fr
  in
  match far with
  | _ when in_way -> sidestep t ~heading_deg fr
  | Some m -> m
  | None -> near t ~heading_deg target fr

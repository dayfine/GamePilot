module Flock = Swsh_readers.Wooloo_flock

type point = { x : float; y : float }

let usual_player = { x = 960.; y = 575. }

(* A blob cut at the bottom edge with at least this radius is a flock south of
   the player: a lone Wooloo there has a radius of about 75 px. *)
let flock_radius_px = 150.

let whole_enough (b : Flock.blob) =
  (not b.cut) || (b.cut_below && b.radius >= flock_radius_px)

let targets ~avoid blobs =
  List.filter
    (fun (b : Flock.blob) ->
      b.kind = Flock.Wool && whole_enough b && not (avoid b))
    blobs

let distance_sq player (b : Flock.blob) =
  let dx = b.x -. player.x and dy = b.y -. player.y in
  (dx *. dx) +. (dy *. dy)

let nearest ~player blobs =
  List.fold_left
    (fun best b ->
      match best with
      | Some kept when distance_sq player kept <= distance_sq player b -> best
      | _ -> Some b)
    None blobs

type kind = Approach | Sidestep | Down | Align | Push

let kind_name = function
  | Approach -> "approach"
  | Sidestep -> "sidestep"
  | Down -> "down"
  | Align -> "align"
  | Push -> "push"

type move = { kind : kind; heading_deg : float; hold_ms : int; settle_ms : int }

let clearance_px = 90.

(* The player counts as level with the target this far below its edge. *)
let level_px = 30.

(* Close enough below: within this of the spot [clearance_px] below. *)
let below_slack_px = 40.

(* Close enough in line to push. *)
let aligned_px = 45.
let ms_per_px = 2.5

(* Further than this from the spot behind a Wooloo, the player closes in on
   it first: a Yamper scatters wool left alone. *)
let far_px = 250.

type times = {
  shortest : int;
  longest : int;
  sidestep : int;
  push : int;
  after_push : int;
  after_move : int;
}

(* After a push, a short settle: the player stays right behind the flock. *)
let ms =
  {
    shortest = 250;
    longest = 1200;
    sidestep = 500;
    push = 1200;
    after_push = 300;
    after_move = 150;
  }

let north = 0.
let east = 90.
let south = 180.
let west = 270.

let hold_for px =
  let held = int_of_float (px *. ms_per_px) in
  max ms.shortest (min ms.longest held)

let sideways ~toward_east = if toward_east then east else west

let hold kind heading_deg hold_ms =
  { kind; heading_deg; hold_ms; settle_ms = ms.after_move }

let distance ~player (b : Flock.blob) = Float.sqrt (distance_sq player b)
let degrees_per_half_turn = 180.
let full_turn = 360.

(* Straight toward a spot, clockwise from screen up, if it is far. *)
let approach ~player (spot : point) =
  let dx = spot.x -. player.x and dy = spot.y -. player.y in
  let d = Float.hypot dx dy in
  if d <= far_px then None
  else
    let deg = Float.atan2 dx (-.dy) *. degrees_per_half_turn /. Float.pi in
    let deg = Float.round (if deg < 0. then deg +. full_turn else deg) in
    Some (hold Approach deg (hold_for d))

let or_else f = function Some m -> m | None -> f ()

let near_move ~player (target : Flock.blob) =
  let dx = target.x -. player.x in
  let behind = target.y +. target.radius +. clearance_px in
  let in_column = Float.abs dx < target.radius +. clearance_px in
  if player.y < target.y +. target.radius +. level_px && in_column then
    hold Sidestep (sideways ~toward_east:(dx <= 0.)) ms.sidestep
  else if player.y < behind -. below_slack_px then
    hold Down south (hold_for (behind -. player.y))
  else if Float.abs dx > aligned_px then
    hold Align (sideways ~toward_east:(dx > 0.)) (hold_for (Float.abs dx))
  else
    {
      kind = Push;
      heading_deg = north;
      hold_ms = ms.push;
      settle_ms = ms.after_push;
    }

(* From below the Wooloo, a straight line to the spot behind it passes clear
   of it. *)
let move_toward ~player (target : Flock.blob) =
  let below = player.y > target.y +. target.radius +. level_px in
  let spot = { x = target.x; y = target.y +. target.radius +. clearance_px } in
  let far = if below then approach ~player spot else None in
  or_else (fun () -> near_move ~player target) far

let describe m (target : Flock.blob) =
  Printf.sprintf "%s (%.0f, %.0f) r %.0f: %.0f deg %d ms, settle %d ms"
    (kind_name m.kind) target.x target.y target.radius m.heading_deg m.hold_ms
    m.settle_ms

let near_aside ~player ~toward_west (target : Flock.blob) ~near_side ~behind_x =
  let dy = target.y -. player.y in
  if near_side && Float.abs dy < target.radius +. level_px then
    hold Sidestep south ms.sidestep
  else if near_side then
    hold Align
      (sideways ~toward_east:toward_west)
      (hold_for (Float.abs (behind_x -. player.x)))
  else if Float.abs dy > aligned_px then
    hold Align (if dy < 0. then north else south) (hold_for (Float.abs dy))
  else
    {
      kind = Push;
      heading_deg = sideways ~toward_east:(not toward_west);
      (* A short push, as long as a sidestep, then the herd looks again. *)
      hold_ms = ms.sidestep;
      settle_ms = ms.after_push;
    }

(* From its far side, a straight line to the spot beside it passes clear of
   it. *)
(* Out of its row first, south, when on the near side; an approach when more
   than 250 px from the spot {!clearance_px} beyond its far edge; a 500 ms push
   with a 300 ms settle. *)
let move_aside ~player ~toward_west (target : Flock.blob) =
  let s = if toward_west then 1. else -1. in
  let reach = target.radius +. clearance_px in
  let behind_x = target.x +. (s *. reach) in
  let near_side = s *. (player.x -. target.x) < reach -. below_slack_px in
  let spot = { x = behind_x; y = target.y } in
  let far = if near_side then None else approach ~player spot in
  or_else
    (fun () -> near_aside ~player ~toward_west target ~near_side ~behind_x)
    far

let ahead ~player (b : Flock.blob) =
  Float.abs (b.x -. player.x) < b.radius +. clearance_px
  && b.y < player.y
  && distance ~player b <= far_px

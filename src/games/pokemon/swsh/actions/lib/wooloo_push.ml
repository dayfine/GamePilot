module Flock = Swsh_readers.Wooloo_flock

type point = { x : float; y : float }

let usual_player = { x = 960.; y = 575. }

let targets ~avoid blobs =
  List.filter
    (fun (b : Flock.blob) ->
      b.kind = Flock.Wool && (not b.cut) && not (avoid b))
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

type kind = Sidestep | Down | Align | Push

let kind_name = function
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
let min_hold_ms = 250
let max_hold_ms = 1200
let sidestep_ms = 500
let push_ms = 1200
let push_settle_ms = 1200
let settle_ms = 150
let north = 0.
let east = 90.
let south = 180.
let west = 270.

let hold_for px =
  let ms = int_of_float (px *. ms_per_px) in
  max min_hold_ms (min max_hold_ms ms)

let sideways ~toward_east = if toward_east then east else west
let hold kind heading_deg hold_ms = { kind; heading_deg; hold_ms; settle_ms }

let move_toward ~player (target : Flock.blob) =
  let dx = target.x -. player.x in
  let behind = target.y +. target.radius +. clearance_px in
  let in_column = Float.abs dx < target.radius +. clearance_px in
  if player.y < target.y +. target.radius +. level_px && in_column then
    hold Sidestep (sideways ~toward_east:(dx <= 0.)) sidestep_ms
  else if player.y < behind -. below_slack_px then
    hold Down south (hold_for (behind -. player.y))
  else if Float.abs dx > aligned_px then
    hold Align (sideways ~toward_east:(dx > 0.)) (hold_for (Float.abs dx))
  else
    {
      kind = Push;
      heading_deg = north;
      hold_ms = push_ms;
      settle_ms = push_settle_ms;
    }

let describe m (target : Flock.blob) =
  Printf.sprintf "%s (%.0f, %.0f) r %.0f: %.0f deg %d ms, settle %d ms"
    (kind_name m.kind) target.x target.y target.radius m.heading_deg m.hold_ms
    m.settle_ms

let move_aside ~player ~toward_west (target : Flock.blob) =
  let s = if toward_west then 1. else -1. in
  let reach = target.radius +. clearance_px in
  let behind_x = target.x +. (s *. reach) in
  let dy = target.y -. player.y in
  let near_side = s *. (player.x -. target.x) < reach -. below_slack_px in
  if near_side && Float.abs dy < target.radius +. level_px then
    hold Sidestep south sidestep_ms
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
      hold_ms = sidestep_ms;
      settle_ms = sidestep_ms;
    }

let ahead ~player (b : Flock.blob) =
  Float.abs (b.x -. player.x) < b.radius +. clearance_px && b.y < player.y

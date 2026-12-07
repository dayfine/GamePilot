module Flock = Swsh_readers.Wooloo_flock
module Plan = Screen_push.Push_plan

type point = Screen_push.Screen_point.t = { x : float; y : float }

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

let centre (b : Flock.blob) = { x = b.x; y = b.y }

let nearest ~player blobs =
  Screen_push.Screen_point.nearest ~centre player blobs

type kind = Plan.kind = Approach | Sidestep | Behind | Align | Push

let kind_name = Plan.kind_name

type move = Plan.move = {
  kind : kind;
  heading_deg : float;
  hold_ms : int;
  settle_ms : int;
}

let north = 0.
let east = 90.
let south = 180.
let west = 270.
let clearance_px = 90.
let ms_per_px = 2.5

(* The player counts as level with a Wooloo 30 px below its edge, and close
   enough 40 px from the spot behind it and 45 px off its line. A Yamper
   scatters wool left alone, so beyond 250 px the player closes in first. A
   push north settles only briefly, so the next look finds the player still
   behind the flock. *)
let north_push : Plan.t =
  {
    clearance_px;
    sidestep_back_px = 30.;
    sidestep_side_px = clearance_px;
    approach_inclusive = false;
    behind_slack_px = 40.;
    aligned_px = 45.;
    far_px = 250.;
    ms_per_px;
    shortest_ms = 250;
    longest_ms = 1200;
    sidestep_ms = 500;
    push_ms = 1200;
    settle_ms = 150;
    push_settle_ms = 300;
    sidestep_to = Away;
    approach = Straight;
  }

(* Sideways, the player steps south out of a Wooloo's row, and a push is
   short, as long as a sidestep, before the herd looks again. *)
let side_push : Plan.t =
  {
    north_push with
    sidestep_back_px = clearance_px -. north_push.behind_slack_px;
    sidestep_side_px = north_push.sidestep_back_px;
    approach_inclusive = true;
    push_ms = north_push.sidestep_ms;
    sidestep_to = Heading south;
  }

let hold_for = Plan.hold_for north_push

let target (b : Flock.blob) : Plan.target =
  { centre = centre b; radius = b.radius }

let distance ~player b = Screen_push.Screen_point.distance player (centre b)

let move_toward ~player b =
  Plan.next north_push ~heading_deg:north ~player (target b)

let move_aside ~player ~toward_west b =
  let heading_deg = if toward_west then west else east in
  Plan.next side_push ~heading_deg ~player (target b)

let describe m (target : Flock.blob) =
  Printf.sprintf "%s (%.0f, %.0f) r %.0f: %.0f deg %d ms, settle %d ms"
    (kind_name m.kind) target.x target.y target.radius m.heading_deg m.hold_ms
    m.settle_ms

let ahead ~player (b : Flock.blob) =
  Float.abs (b.x -. player.x) < b.radius +. clearance_px
  && b.y < player.y
  && distance ~player b <= north_push.far_px

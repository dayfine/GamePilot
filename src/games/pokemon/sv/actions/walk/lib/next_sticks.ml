open Dodge_walk
module Taps = Walk_camera_taps

(* Detours get up to 4 s of tail, skipping tails < 150 ms. *)
let max_tail_ms = 4000
let min_tail_ms = 150

let resumed (state : state) w ~deg ~tap =
  {
    state with
    gap = w.gap;
    plan = w.plan;
    alert = w.alert;
    deg;
    tap;
    steered = Option.is_some tap && Option.is_some w.steer;
    steered_on =
      (match w.steer with
      | Some (_, hits) -> Some hits
      | None -> state.steered_on);
    centre = w.centre;
    ground_center = w.ground_center;
    last_ground = w.last_ground;
    wall = w.wall;
  }

(* A planned walk stops at nothing it reads: it arrives by its clock, and a
   player hidden by a companion is no fall. *)
let fell (setup : setup) (w : watch) =
  Option.is_none setup.planned && Ground_centering.fell w.ground_center

let turned state (w : watch) ~at_ms =
  { (resumed state w ~deg:w.want ~tap:w.tap) with turned_at = at_ms }

let tail_ms setup (state : state) w =
  let need = int_of_float (Pokemon_dodge.to_end_ms w.gap) in
  if need >= min_tail_ms && state.tail_left >= min_tail_ms && setup.rim = 0.
  then Some (min need state.tail_left)
  else None

let tail (state : state) (w : watch) ~ms =
  {
    (resumed state w ~deg:(Pokemon_dodge.to_end w.gap) ~tap:None) with
    tail_left = state.tail_left - ms;
    tail = true;
  }

let on_recording setup moves =
  Pokemon_dodge.on_path (Sv_nav.Recorded_path.of_moves ~yaw:setup.yaw moves)

let calm setup moves (state : state) ~left =
  let gap = on_recording setup (Timed_sticks.last ~hold_ms:left moves) in
  {
    state with
    gap;
    plan = Planned_dodge.calm;
    alert = Alert_escape.calm;
    deg = 0.;
    wall = Wall_turn.start;
  }

let after_battle setup moves state ~now ~left =
  {
    (calm setup moves state ~left) with
    tap = (if setup.lanes then Some Taps.after_battle_pitch else None);
    steered = false;
    battles = state.battles + 1;
    fled_at = Some now;
    turned_at = now;
    centre = Corridor_edges.empty_centre;
    ground_center = Ground_centering.initial;
    last_ground = None;
  }

let first setup moves : state =
  {
    gap = on_recording setup moves;
    plan = Planned_dodge.calm;
    alert = Alert_escape.calm;
    deg = 0.;
    battles = 0;
    tail_left = max_tail_ms;
    tail = false;
    tap = None;
    tap_ready_at = 0.;
    blind_until = 0.;
    fled_at = None;
    played_ms = 0;
    steered = false;
    steered_on = None;
    centre = Corridor_edges.empty_centre;
    ground_center = Ground_centering.initial;
    last_ground = None;
    turned_at = Float.neg_infinity;
    wall = Wall_turn.start;
  }

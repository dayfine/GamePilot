open Dodge_walk
open Stick_turns
module Taps = Walk_camera_taps

(* Detours get up to 4 s of tail, skipping tails < 150 ms. *)
let max_tail_ms = 4000
let min_tail_ms = 150

(* The time from a turn's frame to the next sticks' start, in which the old ones
   run on: between 100 and 250 ms on a console. *)
let swap_ms = 160

let resumed (state : state) (w : watch) ~deg ~tap =
  {
    state with
    runs_on = None;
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
    camera = w.camera;
  }

(* A planned walk's turn lets nothing go; its end does. *)
let keeps_sticks (setup : setup) (w : watch) =
  Option.is_some setup.planned && not w.arrived

let held_on (setup : setup) (state : state) w ~start ~at_ms rest next =
  if not (keeps_sticks setup w) then next
  else
    let into_ms = at_ms -. start and turned_by = state.deg in
    let runs_on = Some { at_ms; into_ms; turned_by; moves = rest } in
    { next with runs_on; turned_at = at_ms }

let turned setup (state : state) (w : watch) ~start ~at_ms rest =
  let next = resumed state w ~deg:w.want ~tap:w.tap in
  { next with turned_off = state.turned_off || w.want <> 0. }
  |> held_on setup state w ~start ~at_ms rest

(* A planned walk that never turned has no detour to finish: its place falls
   short only where no picture was read, as when a door takes the player. *)
let has_detour (setup : setup) (state : state) =
  Option.is_none setup.planned || state.turned_off

(* A dodge held on past the line's end leaves that end behind: a run back to it
   would go where the camera does not look, for a point nothing needs. *)
let beside_deg = 90.

let past_end (setup : setup) (w : watch) =
  Option.is_some setup.planned
  && Float.abs (Pokemon_dodge.to_end w.gap) > beside_deg

let tail_ms (setup : setup) (state : state) (w : watch) ~left =
  let need = int_of_float (Pokemon_dodge.to_end_ms w.gap) in
  if
    has_detour setup state
    && (not (past_end setup w))
    && need - left >= min_tail_ms
    && state.tail_left >= min_tail_ms
    && setup.rim = 0.
  then Some (min need state.tail_left)
  else None

(* Off to the line's end, or on past the Pokémon still being passed: the way back
   to the line may lead at it. *)
let tail (state : state) (w : watch) ~ms =
  let deg =
    if Planned_dodge.dodging w.plan || Wall_turn.turning w.wall then state.deg
    else Pokemon_dodge.to_end w.gap
  in
  {
    (resumed state w ~deg ~tap:None) with
    tail_left = state.tail_left - ms;
    tail = true;
  }

let tail_due (setup : setup) (state : state) (w : watch) ~left =
  Option.is_some setup.planned
  && (not setup.standing) && left <= swap_ms
  && Option.is_some (tail_ms setup state w ~left)

let onto_stands (setup : setup) (state : state) (w : watch) =
  let state = resumed state w ~deg:0. ~tap:None in
  ( { setup with recording = setup.stands; stands = []; standing = true },
    { state with plan = Planned_dodge.standing state.plan; tail = false } )

(* Less moves the player nowhere else in a stretch's time. *)
let least_deg = 1.

let turns (state : state) = function
  | None -> false
  | Some (r : runs_on) -> Float.abs (state.deg -. r.turned_by) >= least_deg

let sent ~(before : state) (state : state) ~start moves =
  let asked_ms =
    Option.fold ~none:start ~some:(fun (r : runs_on) -> r.at_ms) before.runs_on
  in
  let batch : Sent_sticks.batch =
    {
      asked_ms;
      from_ms = start;
      moves = turned_moves state.deg moves;
      turned = turns state before.runs_on;
    }
  in
  { state with sent = Sent_sticks.add state.sent batch }

(* The old sticks ran on from the turn's frame to these ones' start. *)
let ran_on (setup : setup) (state : state) ~start (r : runs_on) =
  let dt_ms = Float.max 0. (start -. r.at_ms) in
  let camera_turn =
    Sv_nav.Recorded_path.camera_turn ~yaw:setup.yaw r.moves ~from_ms:r.into_ms
      ~to_ms:(r.into_ms +. dt_ms)
  and stick = stick_at ~ms:(int_of_float r.into_ms) r.moves in
  let gap =
    Pokemon_dodge.moved state.gap ~camera_turn ~stick ~dt_ms ~deg:r.turned_by
  in
  let plan = Planned_dodge.moved state.plan ~walk:gap ~dt_ms in
  { state with gap; plan; runs_on = None }

let after_run_on setup (state : state) ~start =
  Option.fold ~none:state ~some:(ran_on setup state ~start) state.runs_on

let left_after_swap (state : state) left =
  if Option.is_some state.runs_on then max (min left swap_ms) (left - swap_ms)
  else left

(* By the walk's place the sticks before are less far along than they are. *)
let moves_left (state : state) moves ~hold_ms =
  let left = Timed_sticks.last ~hold_ms moves in
  match state.runs_on with
  | None -> left
  | Some r ->
      let from_ms = Timed_sticks.total_ms r.moves - hold_ms
      and to_ms = int_of_float r.into_ms + swap_ms in
      Bend_played.without left
        ~ms:(Bend_played.turning_ms ~from_ms ~to_ms r.moves)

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
    runs_on = None;
    turned_off = false;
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
    camera = Counted_tilt.after_battle ~t_ms:now;
  }

let first (setup : setup) moves : state =
  let tilt =
    Option.fold setup.planned ~none:Counted_tilt.usual
      ~some:(fun (leg : Planned_dodge.leg) -> leg.tilt)
  in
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
    turned_off = false;
    runs_on = None;
    wall = Wall_turn.start;
    sent = Sent_sticks.none;
    camera = Counted_tilt.start ~tilt ~t_ms:0.;
  }

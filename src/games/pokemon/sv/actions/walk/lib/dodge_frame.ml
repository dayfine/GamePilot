module Walk = Sv_rules.Walk_args
module Taps = Walk_camera_taps
module Input = Sv_actions.Story_input

type seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  landmark : Camera_aim.sighting list;
  ground : Sv_readers.Ground_ahead.t option;
  marks : Sv_readers.Alert_mark.mark list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Overworld_camera.pokemon list;
  keyframe : Sv_rules.Keyframe_gate.hit list option;
  corridor : Sv_readers.Corridor_surface.reading option;
  walkable_ground : Sv_readers.Walkable_ground.reading option;
}

type turn_cfg = {
  min_turn_ms : float;
  min_turn_change_deg : float;
  corridor_turn_change_deg : float;
  still : float;
  flee_change_deg : float;
}

(* Hold a turn >= 500 ms and require >= 15 deg change (or >= 5 deg while
   corridor-centering, or return to 0) so flickering sightings do not
   cancel/resend stick batches and cause pauses. *)
let tcfg =
  {
    min_turn_ms = 500.;
    min_turn_change_deg = 15.;
    corridor_turn_change_deg = 5.;
    still = 0.2;
    flee_change_deg = 5.;
  }

let still = tcfg.still

type tap = Taps.tap
type follow = Taps.follow

type state = {
  gap : Pokemon_dodge.t;
  alert : Alert_escape.t;
  deg : float;
  battles : int;
  tail_left : int;
  tail : bool;
  tap : tap option;
  tap_ready_at : float;
  blind_until : float;
  fled_at : float option;
  played_ms : int;
  steered : bool;
  steered_on : Sv_rules.Keyframe_gate.hit list option;
  centre : Corridor_edges.centre_state;
  ground_center : Ground_centering.state;
}

type setup = {
  avoid : bool;
  lanes : bool;
  rim : float;
  follow : follow option;
  arrive_x_px : int option;
  keyframe : Sv_rules.Keyframe_gate.t option;
  streak : Sv_rules.Keyframe_gate.streak ref;
  yaw : Sv_rules.camera_yaw;
  steer : Sv_rules.Keyframe_steer.t option;
  total_ms : int;
  recording : Walk.stick_move list;
  steer_reached : int ref;
}

let turned_move deg (m : Walk.stick_move) =
  let x, y = Pokemon_dodge.turned deg (m.x, m.y) in
  { m with x; y }

(* The stick the recording holds [ms] into the moves. *)
let rec stick_at ~ms = function
  | [] -> (0., 0.)
  | (m : Walk.stick_move) :: rest ->
      if ms < m.hold_ms then (m.x, m.y) else stick_at ~ms:(ms - m.hold_ms) rest

let rocks_along stick rocks =
  if Float.hypot (fst stick) (snd stick) < still then []
  else List.map (Pokemon_dodge.along ~stick) rocks

let pokemon_along stick sightings =
  if Float.hypot (fst stick) (snd stick) < still then []
  else
    List.filter_map Pokemon_dodge.ground_position sightings
    |> List.map (Pokemon_dodge.along ~stick)

let presses deg rest =
  List.filter_map
    (fun m -> Input.stick_move_press ~release_ms:0 (turned_move deg m))
    rest

(* What a batch's frames add up to: the walk's place off its line, and the
   turn the last frame asked for. *)
type watch = {
  mutable gap : Pokemon_dodge.t;
  mutable alert : Alert_escape.t;
  mutable seen_at : float;
  mutable want : float;
  mutable tap : tap option;
  mutable ground : Sv_readers.Ground_ahead.t option;
  mutable arrived : bool;
  mutable steer :
    (Sv_rules.Keyframe_steer.correction * Sv_rules.Keyframe_gate.hit list)
    option;
  mutable centre : Corridor_edges.centre_state;
  mutable ground_center : Ground_centering.state;
}

(* After a flee the Pokémon fled from stands by the player still, and comes
   again: the turn that clears the nearest one in the first frames, within
   this many seconds of running, is held as from one that shows a "!". *)
let fled_look_ms = 500.
let beside_s = 2.5

let fled_from (state : state) ~t_ms pokemon =
  match (state.fled_at, Pokemon_dodge.nearest pokemon) with
  | Some at, Some p
    when t_ms -. at <= fled_look_ms && Float.hypot p.ahead p.side <= beside_s ->
      Pokemon_dodge.clear_of p
  | _ -> 0.

(* A ground Pokémon showing a "?" near the way ahead gets a gentle sidestep;
   high airborne marks (y < 200 px, e.g. flying Venomoth/Masquerain) and side
   marks outside the forward cone (|off| >= 14 deg) are passed straight. *)
let curious_min_h_px = 20.
let curious_min_y_px = 200.
let curious_cone_deg = 14.
let curious_clear_deg = 22.
let curious_max_deg = 22.
let focal_px = Sv_rules.Camera_focal.full_hd_px
let centre_x = 960.
let half_turn_deg = 180.
let rad_to_deg = half_turn_deg /. Float.pi

let curious_bearing_deg (mark : Sv_readers.Curious_mark.mark) =
  let x, _ = Sv_readers.Curious_mark.centre mark in
  atan ((x -. centre_x) /. focal_px) *. rad_to_deg

let curious_turn ~stick:(sx, sy) (seen : seen) =
  match seen.curious with
  | m :: _
    when m.h >= curious_min_h_px && m.y >= curious_min_y_px
         && Float.hypot sx sy >= still ->
      let stick_deg = Float.atan2 sx sy *. rad_to_deg in
      let off = curious_bearing_deg m -. stick_deg in
      if Float.abs off >= curious_cone_deg then 0.
      else
        let side = if off >= 0. then 1. else -1. in
        let want = off -. (side *. curious_clear_deg) in
        Float.max (-.curious_max_deg) (Float.min curious_max_deg want)
  | _ -> 0.

let noticed w ~(state : state) ~t_ms ~stick (seen : seen) =
  let held = state.deg and off_line = Pokemon_dodge.off_line w.gap in
  let alert =
    Alert_escape.noticed w.alert ~t_ms ~stick ~held ~off_line seen.marks
  in
  let fled = fled_from state ~t_ms (pokemon_along stick seen.pokemon) in
  let curious = curious_turn ~stick seen in
  if fled <> 0. && not (Alert_escape.fleeing alert ~t_ms) then
    Alert_escape.turned alert ~t_ms ~deg:fled
  else if curious <> 0. && seen.marks = [] then
    Alert_escape.turned alert ~t_ms ~deg:curious
  else alert

let corridor_want w reading pokemon =
  let next_c, centre_deg = Corridor_edges.centre_step w.centre reading in
  w.centre <- next_c;
  if Pokemon_dodge.avoiding w.gap then
    Corridor_edges.clamp_away_from_wall reading
      (Pokemon_dodge.turn w.gap pokemon)
  else centre_deg

let read_avoid w ~stick (seen : seen) =
  let pokemon = pokemon_along stick seen.pokemon in
  w.gap <-
    Pokemon_dodge.seen_rocks
      (Pokemon_dodge.seen w.gap pokemon)
      (rocks_along stick seen.rocks);
  w.want <-
    (match seen.corridor with
    | Some reading -> corridor_want w reading pokemon
    | None -> Pokemon_dodge.turn w.gap pokemon)

(* A frame of a batch sent at [start] and turned by [deg]: whether to stop it
   for another turn. *)
(* The turn the frame's ground or Pokémon ask for. While the camera swings a
   sighting's place is not the line's. *)
let read_frame setup w ~(state : state) ~t_ms ~stick (seen : seen) =
  let blind = t_ms < state.blind_until in
  match seen.ground with
  | Some g when setup.lanes ->
      if not blind then (
        w.ground <- Some g;
        w.want <- Ground_lanes.turn w.gap ~rim:setup.rim ~held:state.deg g)
  | _ when setup.avoid && not blind -> read_avoid w ~stick seen
  | _ -> ()

(* The followed landmark at or right of [arrive_x_px]: a near item beam
   slides past the player's right as the walk reaches it. *)
let arrived setup (seen : seen) =
  match setup.arrive_x_px with
  | Some x ->
      List.exists
        (fun (s : Camera_aim.sighting) -> s.left_px >= x)
        seen.landmark
  | None -> false

(* The key-frame gate held on its readings in a row ({!Sv_rules.Keyframe_gate}):
   the walk is at the place. *)
let at_keyframe setup (seen : seen) =
  match (setup.keyframe, seen.keyframe) with
  | Some gate, Some hits ->
      let hits = Sv_rules.Keyframe_steer.gate_hits setup.keyframe hits in
      setup.streak := Sv_rules.Keyframe_gate.step gate !(setup.streak) hits;
      Sv_rules.Keyframe_gate.reached gate !(setup.streak)
  | _ -> false

let corridor_tap w ~t_ms =
  if Pokemon_dodge.avoiding w.gap || Alert_escape.fleeing w.alert ~t_ms then ()
  else
    match Corridor_edges.centre_camera_tap w.centre with
    | Some (next_c, tap) ->
        w.centre <- next_c;
        w.tap <- Some tap
    | None -> ()

let follow_tap setup w ~(state : state) ~t_ms (seen : seen) =
  match setup.follow with
  | Some f when t_ms >= state.tap_ready_at ->
      w.tap <- Taps.tap_for f seen.landmark
  | None when Option.is_some seen.corridor && t_ms >= state.tap_ready_at ->
      corridor_tap w ~t_ms
  | _ -> ()

(* The recording's ms a frame of a batch sent at [start] is at: the way made
   along the line counts, as the batch's time left is reckoned. *)
let recording_ms (state : state) ~start ~t_ms =
  float_of_int state.played_ms
  +.
  if state.tail then 0.
  else Pokemon_dodge.progress ~deg:state.deg ~ms:(t_ms -. start)

(* The recording's own camera turn between two of its ms. *)
let turned setup ~from_ms ~to_ms =
  Sv_nav.Recorded_path.camera_turn ~yaw:setup.yaw setup.recording ~from_ms
    ~to_ms

(* The camera tapped back onto the heading the waypoint key frames want
   (Sv_rules.Keyframe_steer), once the last tap has settled, on a reading not
   already steered on; a followed landmark steers instead when there is one. *)
module S = Sv_rules.Keyframe_steer

(* The waypoint the reading steers on, kept as the latest that held. *)
let steer_reading (setup : setup) steer ~at_ms hits =
  let read =
    S.read steer ~reached:!(setup.steer_reached) ~turned:(turned setup) ~at_ms
      (S.steer_hits setup.keyframe hits)
  in
  Option.iter
    (fun (c : S.correction) ->
      setup.steer_reached := max !(setup.steer_reached) c.waypoint)
    read;
  read

let steering_tap (setup : setup) deg : tap =
  {
    side = (if deg > 0. then 1. else -1.);
    up = 0.;
    ms = S.tap_ms ~rate_deg_per_ms:setup.yaw.running deg;
  }

(* Only fire small camera steering taps when walking close to straight ahead so
   a mid-dodge return does not stack with a camera tap; large heading errors
   (>= 15 deg) still correct immediately rather than letting the walk drift
   into a wall. *)
let max_steer_dodge_deg = 15.
let urgent_steer_deg = 15.

let steer_from (setup : setup) (w : watch) ~(state : state) steer ~at_ms hits =
  match steer_reading setup steer ~at_ms hits with
  | Some c
    when Float.abs state.deg <= max_steer_dodge_deg
         || Float.abs c.off_deg >= urgent_steer_deg ->
      Option.iter
        (fun deg ->
          w.tap <- Some (steering_tap setup deg);
          w.steer <- Some (c, hits))
        (S.steer_deg steer c)
  | _ -> ()

let steer_tap (setup : setup) (w : watch) ~start ~(state : state) ~t_ms
    (seen : seen) =
  match (setup.steer, seen.keyframe, setup.follow) with
  | Some steer, Some hits, None
    when t_ms >= state.tap_ready_at +. S.reading_lag_ms
         && t_ms >= state.blind_until
         && state.steered_on <> Some hits ->
      steer_from setup w ~state steer
        ~at_ms:(recording_ms state ~start ~t_ms)
        hits
  | _ -> ()

let turn_changed w ~deg =
  let min_change =
    if Ground_centering.engaged w.ground_center then
      tcfg.corridor_turn_change_deg
    else tcfg.min_turn_change_deg
  in
  (w.want = 0. && deg <> 0.) || Float.abs (w.want -. deg) >= min_change

let should_stop_batch w ~start ~deg ~was_fleeing ~t_ms =
  let reversed = was_fleeing && deg *. w.want < 0. in
  let at_once =
    Alert_escape.fleeing w.alert ~t_ms
    && (not reversed)
    && Float.abs (w.want -. deg) >= tcfg.flee_change_deg
  in
  w.arrived
  || Ground_centering.fell w.ground_center
  || (turn_changed w ~deg && (at_once || t_ms -. start >= tcfg.min_turn_ms))
  || Option.is_some w.tap

(* A frame of a batch sent at [start] and turned by [deg]: whether to stop it
   for another turn. A steering tap is no turn off the line: it puts the
   heading back where the walk's pose already has it, so the pose leaves it
   out ([pose_moves], the moves without it). *)
let ground_reading (wg : Sv_readers.Walkable_ground.reading) :
    Ground_centering.reading =
  {
    left_walkable = wg.left;
    center_walkable = wg.centre;
    right_walkable = wg.right;
    left_hazard = wg.left_hazard;
    right_hazard = wg.right_hazard;
    player_anchor = wg.player_anchor;
  }

let actively_dodging w ~t_ms =
  Alert_escape.fleeing w.alert ~t_ms
  || Pokemon_dodge.avoiding w.gap
     && Float.abs w.want >= tcfg.min_turn_change_deg

let center_clear_min = 0.45

let ground_override_ready (r : Ground_centering.reading) =
  r.center_walkable < center_clear_min
  && Float.max r.left_walkable r.right_walkable >= center_clear_min

let apply_ground_centering w ~(state : state) ~t_ms (seen : seen) =
  match seen.walkable_ground with
  | None -> ()
  | Some wg ->
      let r = ground_reading wg in
      let next_gc, gc_deg = Ground_centering.step w.ground_center r in
      w.ground_center <- next_gc;
      let dodging = actively_dodging w ~t_ms in
      if
        (not dodging) && ground_override_ready r && t_ms >= state.blind_until
        && gc_deg <> 0.
      then w.want <- gc_deg;
      w.want <-
        (if dodging then
           Ground_centering.safe_dodge_deg w.ground_center r w.want
         else Ground_centering.clamp_away_from_hazard r w.want)

let on_frame setup w ~start ~(state : state) ~pose_moves rest ~t_ms
    (seen : seen) =
  let deg = state.deg in
  let stick = stick_at ~ms:(int_of_float (t_ms -. start)) rest in
  let camera_turn =
    Sv_nav.Recorded_path.camera_turn ~yaw:setup.yaw pose_moves
      ~from_ms:(w.seen_at -. start) ~to_ms:(t_ms -. start)
  in
  w.gap <-
    Pokemon_dodge.moved w.gap ~camera_turn ~stick ~dt_ms:(t_ms -. w.seen_at)
      ~deg;
  w.seen_at <- t_ms;
  read_frame setup w ~state ~t_ms ~stick seen;
  w.alert <- noticed w ~state ~t_ms ~stick seen;
  w.want <- Alert_escape.turn w.alert ~t_ms ~held:deg ~want:w.want;
  if setup.avoid then w.want <- Pokemon_dodge.clear_of_ground w.gap w.want;
  Option.iter
    (fun r -> w.want <- Corridor_edges.clamp_away_from_wall r w.want)
    seen.corridor;
  apply_ground_centering w ~state ~t_ms seen;
  follow_tap setup w ~state ~t_ms seen;
  if Option.is_none w.tap then steer_tap setup w ~start ~state ~t_ms seen;
  w.arrived <- arrived setup seen || at_keyframe setup seen;
  let was_fleeing = Alert_escape.fleeing state.alert ~t_ms in
  should_stop_batch w ~start ~deg ~was_fleeing ~t_ms

let shares row =
  String.concat " " (List.map (Printf.sprintf "%.2f") (Array.to_list row))

let ground_text = function
  | Some (g : Sv_readers.Ground_ahead.t) ->
      Printf.sprintf " Not grass near [%s], far [%s]." (shares g.near)
        (shares g.far)
  | None -> ""

let turn_text w ~left ~at_ms =
  let verb =
    if Alert_escape.fleeing w.alert ~t_ms:at_ms then
      "a Pokémon noticed us, running from it at"
    else if
      (not (Pokemon_dodge.avoiding w.gap))
      && Ground_centering.engaged w.ground_center
    then "corridor centering"
    else "turning"
  in
  Printf.sprintf
    "Pokémon dodging: %s %.0f deg (%.1f s off the line), %d ms left.%s" verb
    w.want
    (Pokemon_dodge.off_line w.gap)
    left (ground_text w.ground)

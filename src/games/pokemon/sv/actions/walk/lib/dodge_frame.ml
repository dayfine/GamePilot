open Dodge_walk
open Stick_turns
module Taps = Walk_camera_taps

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
  w.alert <- Notice_turn.noticed w ~state ~t_ms ~stick seen;
  w.want <- Alert_escape.turn w.alert ~t_ms ~held:deg ~want:w.want;
  if setup.avoid then w.want <- Pokemon_dodge.clear_of_ground w.gap w.want;
  Option.iter
    (fun r -> w.want <- Corridor_edges.clamp_away_from_wall r w.want)
    seen.corridor;
  Dodge_ground.apply w ~state ~t_ms seen;
  follow_tap setup w ~state ~t_ms seen;
  if Option.is_none w.tap then
    Keyframe_tap.steer_tap setup w ~start ~state ~t_ms seen;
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

module Overworld_camera = Sv_avoid.Overworld_camera
module Ground_centering = Sv_avoid.Ground_centering
module Line_place = Sv_avoid.Line_place
module Pokemon_dodge = Sv_avoid.Pokemon_dodge
module Walk = Sv_rules.Walk_args
module Motion = Sv_motion.Motion
open Sv_dodging.Stick_turns

type seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  marks : Sv_readers.Alert_mark.mark list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Overworld_camera.pokemon list;
  walkable_ground : Sv_readers.Walkable_ground.reading option;
}

let motion = Motion.on_foot_by_push

type state = {
  gap : Pokemon_dodge.t;
  alert : Alert_escape.t;
  deg : float;
  battles : int;
  tail_left : int;
  tail : bool;
  blind_until : float;
  fled_at : float option;
  ground_center : Ground_centering.state;
}

(* What a batch's frames add up to: the walk's place off its line, and the
   turn the last frame asked for. *)
type watch = {
  mutable gap : Pokemon_dodge.t;
  mutable alert : Alert_escape.t;
  mutable seen_at : float;
  mutable want : float;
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

(* Seen from the player, as from this stick's way; none at a pause. *)
let rocks_along stick rocks =
  if Float.hypot (fst stick) (snd stick) < still then []
  else List.map (Line_place.along ~stick) rocks

let pokemon_along stick sightings =
  if Float.hypot (fst stick) (snd stick) < still then []
  else
    List.filter_map Pokemon_dodge.ground_position sightings
    |> List.map (Line_place.along ~stick)

let noticed w ~(state : state) ~t_ms ~stick (seen : seen) =
  let held = state.deg
  and off_line = Line_place.off_line (Pokemon_dodge.line w.gap) in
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

let read_avoid w ~stick (seen : seen) =
  let pokemon = pokemon_along stick seen.pokemon in
  w.gap <-
    Pokemon_dodge.seen_rocks
      (Pokemon_dodge.seen w.gap pokemon)
      (rocks_along stick seen.rocks);
  w.want <- Pokemon_dodge.turn w.gap pokemon

(* The turn the frame's Pokémon ask for. While the camera swings a sighting's
   place is not the line's. *)
let read_frame w ~(state : state) ~t_ms ~stick (seen : seen) =
  if t_ms >= state.blind_until then read_avoid w ~stick seen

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
  Ground_centering.fell w.ground_center
  || (turn_changed w ~deg && (at_once || t_ms -. start >= tcfg.min_turn_ms))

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

let apply_ground_centering w ~(state : state) ~t_ms (seen : seen) =
  match seen.walkable_ground with
  | None -> ()
  | Some wg ->
      let r = ground_reading wg in
      let next_gc, gc_deg = Ground_centering.step w.ground_center r in
      w.ground_center <- next_gc;
      let dodging = actively_dodging w ~t_ms in
      let centred = gc_deg <> 0. && Ground_centering.only_a_side_is_clear r in
      if centred && (not dodging) && t_ms >= state.blind_until then
        w.want <- gc_deg;
      w.want <-
        (if dodging then
           Ground_centering.safe_dodge_deg w.ground_center r w.want
         else Ground_centering.clamp_away_from_hazard r w.want)

(* A frame of a batch sent at [start] and turned by [deg]: whether to stop it
   for another turn. *)
let on_frame w ~start ~(state : state) moves ~t_ms (seen : seen) =
  let deg = state.deg in
  let stick =
    Sv_motion.Sent_sticks.stick_at ~ms:(int_of_float (t_ms -. start)) moves
  in
  let camera_turn =
    Motion.turned motion moves
      { from_ms = w.seen_at -. start; until_ms = t_ms -. start }
  in
  w.gap <-
    Pokemon_dodge.moved w.gap ~camera_turn ~stick ~dt_ms:(t_ms -. w.seen_at)
      ~deg;
  w.seen_at <- t_ms;
  read_frame w ~state ~t_ms ~stick seen;
  w.alert <- noticed w ~state ~t_ms ~stick seen;
  w.want <- Alert_escape.turn w.alert ~t_ms ~held:deg ~want:w.want;
  w.want <- Pokemon_dodge.clear_of_ground w.gap w.want;
  apply_ground_centering w ~state ~t_ms seen;
  let was_fleeing = Alert_escape.fleeing state.alert ~t_ms in
  should_stop_batch w ~start ~deg ~was_fleeing ~t_ms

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
    "Pokémon dodging: %s %.0f deg (%.1f s off the line), %d ms left." verb
    w.want
    (Line_place.off_line (Pokemon_dodge.line w.gap))
    left

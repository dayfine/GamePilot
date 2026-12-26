open Dodge_walk
open Stick_turns

let fleeing alert plan ~t_ms =
  Alert_escape.fleeing alert ~t_ms || Planned_dodge.escaping plan ~t_ms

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

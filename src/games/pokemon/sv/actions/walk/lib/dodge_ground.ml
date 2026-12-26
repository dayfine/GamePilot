open Dodge_walk
open Stick_turns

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

let apply w ~(state : state) ~t_ms (seen : seen) =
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

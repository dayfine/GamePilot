open Dodge_walk
open Stick_turns

(* A planned walk stops at nothing it reads: it arrives by its clock, and a
   player hidden by a companion, or whose pack is not red, is no fall. *)
let fell (setup : setup) (w : watch) =
  Option.is_none setup.planned && Ground_centering.fell w.ground_center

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

(* On its line a planned walk runs ground its recording proved, open or beside a
   rock: there the ground's look turns nothing, it only keeps a dodge off a
   hazard. Off it by this much the ground is not known and is centred on. *)
let off_route = 0.3

let centring_allowed (setup : setup) w =
  Option.is_none setup.planned
  || Float.abs (Pokemon_dodge.off_line w.gap) >= off_route

let centring setup w =
  Ground_centering.engaged w.ground_center && centring_allowed setup w

let actively_dodging w ~t_ms =
  Notice_turn.fleeing w.alert w.plan ~t_ms
  || Planned_dodge.dodging w.plan
  || Pokemon_dodge.avoiding w.gap
     && Float.abs w.want >= tcfg.min_turn_change_deg

let center_clear_min = 0.45

let ground_override_ready (r : Ground_centering.reading) =
  r.center_walkable < center_clear_min
  && Float.max r.left_walkable r.right_walkable >= center_clear_min

(* A planned dodge has weighed the ground already ({!Planned_turn}). *)
let clear_of_hazard (setup : setup) w r ~dodging =
  match setup.planned with
  | Some _ when dodging -> w.want
  | None when dodging ->
      Ground_centering.safe_dodge_deg w.ground_center r w.want
  | _ -> Ground_centering.clamp_away_from_hazard r w.want

let centred_on setup w ~(state : state) ~t_ms r =
  (not (actively_dodging w ~t_ms))
  && centring_allowed setup w && ground_override_ready r
  && t_ms >= state.blind_until

let apply (setup : setup) w ~(state : state) ~t_ms (seen : seen) =
  match seen.walkable_ground with
  | None -> ()
  | Some wg ->
      w.last_ground <- Some wg;
      let r = ground_reading wg in
      let next_gc, gc_deg = Ground_centering.step w.ground_center r in
      w.ground_center <- next_gc;
      let dodging = actively_dodging w ~t_ms in
      if gc_deg <> 0. && centred_on setup w ~state ~t_ms r then w.want <- gc_deg;
      w.want <- clear_of_hazard setup w r ~dodging

let apply_last setup w ~(state : state) ~t_ms ~want =
  match Option.map ground_reading w.last_ground with
  | Some r when centring setup w && centred_on setup w ~state ~t_ms r -> ()
  | Some r ->
      w.want <- want;
      let dodging = actively_dodging w ~t_ms in
      w.want <- clear_of_hazard setup w r ~dodging
  | None -> w.want <- want

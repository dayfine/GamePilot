open Dodge_walk
open Stick_turns
module Estimate = Sv_place.Walk_estimate

type weighed = { estimate : Estimate.t; walk : state; turn_due : bool }

let turn_changed walk =
  let { Batch_turn.deg; want; _ } = walk.turn in
  is_another ~centring:(Dodge_ground.centres walk.ground walk.known) ~deg want

let waited walk ~t_ms =
  Sv_avoid.Wall_turn.turning walk.wall
  || t_ms -. walk.turn.since_ms >= tcfg.min_turn_ms

let leaves_its_room walk ~room =
  let { Batch_turn.deg; want; _ } = walk.turn in
  Planned_turn.past_room walk ~room
  && Float.abs (want -. deg) >= tcfg.flee_change_deg

let flees batch walk ~t_ms =
  let { Batch_turn.deg; want; _ } = walk.turn in
  let escaping plan = Sv_avoid.Planned_dodge.escaping plan ~t_ms in
  escaping walk.known.plan
  && flees_at_once ~was_fleeing:(escaping batch.plan_before) ~deg want

(* A turn waits out the least time of the one before it, but for a "!", the end
   of the room and a rock run into. *)
let turn_due batch walk ~room ~t_ms =
  leaves_its_room walk ~room
  || (turn_changed walk && (flees batch walk ~t_ms || waited walk ~t_ms))

let look { began_ms; _ } walk ~room ~t_ms ~stick (seen : Sv_avoid.Seen_on_run.t)
    =
  match seen.things with
  | None -> Planned_turn.between_looks walk ~began_ms ~room ~t_ms
  | Some _ when t_ms < began_ms -> Planned_turn.keep_to_room walk ~room ~t_ms
  | Some things -> Planned_turn.read walk ~room ~t_ms ~stick things

let with_ground (seen : Sv_avoid.Seen_on_run.t) walk =
  let seen_too = Dodge_ground.seen walk.ground in
  {
    walk with
    ground = Option.fold ~none:walk.ground ~some:seen_too seen.ground;
  }

let on_the_ground { began_ms; _ } walk ~t_ms =
  let want =
    Dodge_ground.turn walk.ground walk.known ~began_ms ~t_ms
      ~want:walk.turn.want
  in
  { walk with turn = Batch_turn.wants walk.turn want }

let held estimate walk ~t_ms =
  match Sv_avoid.Wall_turn.stands_since walk.wall with
  | Some from_ms -> Estimate.held estimate ~from_ms ~to_ms:t_ms
  | None -> estimate

(* The ground, then a rock, change the walk's own way; a dodge's turn stands.
   The ground is told of the frame first, so that no older look is weighed. *)
let on_frame ~room estimate batch walk ~t_ms (seen : Sv_avoid.Seen_on_run.t) =
  let estimate = Estimate.on_screen estimate ~t_ms in
  let stick =
    Sv_motion.Sent_sticks.stick_at
      ~ms:(int_of_float (t_ms -. batch.began_ms))
      batch.sent
  in
  let known =
    Known_on_plane.moved_on estimate walk.known ~to_ms:t_ms ~stick
      ~deg:walk.turn.deg
  in
  let walk = with_ground seen { walk with known } in
  let room = Sv_avoid.Free_way.within room (Asked_way.beside walk) in
  let walk = look batch walk ~room ~t_ms ~stick seen in
  let walk = on_the_ground batch walk ~t_ms in
  let walk =
    Planned_turn.from_wall estimate batch walk ~t_ms ~stick seen.ground_motion
  in
  {
    estimate = held estimate walk ~t_ms;
    walk;
    turn_due = turn_due batch walk ~room ~t_ms;
  }

let way_text walk =
  let { Batch_turn.want; _ } = walk.turn in
  let off_line = Sv_avoid.Line_place.off_line walk.known.walk in
  if Sv_avoid.Wall_turn.turning walk.wall then
    Sv_avoid.Wall_turn.text walk.wall ~deg:want
  else if Sv_avoid.Planned_dodge.dodging walk.known.plan then "turning"
  else if want = 0. then "running on along the line at"
  else if want *. off_line < 0. then "on the way back at"
  else "away from the line at"

let believed_text ({ walk; plan; _ } : Known_on_plane.t) =
  let place (p : Sv_avoid.Overworld_camera.pokemon) =
    Printf.sprintf "%.1f s ahead %.1f right" p.ahead p.side
  in
  match Sv_avoid.Planned_dodge.believed plan ~walk with
  | [] -> " No Pokémon believed."
  | seen -> " Believed: " ^ String.concat "; " (List.map place seen) ^ "."

let turn_text walk ~left_ms ~at_ms =
  let verb =
    if Sv_avoid.Planned_dodge.escaping walk.known.plan ~t_ms:at_ms then
      "a Pokémon noticed us, running from it at"
    else way_text walk
  in
  Printf.sprintf
    "Pokémon dodging: %s %.0f deg (%.1f s off the line), %d ms left.%s" verb
    walk.turn.want
    (Sv_avoid.Line_place.off_line walk.known.walk)
    left_ms (believed_text walk.known)

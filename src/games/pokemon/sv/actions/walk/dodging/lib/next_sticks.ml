open Dodge_walk
module Estimate = Sv_place.Walk_estimate
module Line = Sv_avoid.Line_place
module Planned = Sv_avoid.Planned_dodge

let swap_ms estimate = (Estimate.delays estimate).swap_ms
let starts_ms estimate ~at_ms = at_ms +. float_of_int (swap_ms estimate)
let with_turn walk turn = { walk with turn }
let turned walk ~at_ms = with_turn walk (Batch_turn.turned walk.turn ~at_ms)

let on_as_it_ran walk ~at_ms =
  with_turn walk (Batch_turn.as_it_ran walk.turn ~at_ms)

let held_on walk ~at_ms = with_turn walk (Batch_turn.held_on walk.turn ~at_ms)

let left_after_swap estimate walk left =
  let swap_ms = swap_ms estimate in
  if Option.is_some walk.turn.asked_ms then
    max (min left swap_ms) (left - swap_ms)
  else left

(* By the walk's place the sticks before are less far along than they are. *)
let moves_left estimate walk moves ~hold_ms =
  let left = Sv_motion.Stick_moves.last ~hold_ms moves in
  match walk.turn.asked_ms with
  | None -> left
  | Some at_ms ->
      let motion = Estimate.motion estimate in
      let from = Estimate.at estimate ~t_ms:(starts_ms estimate ~at_ms) in
      let ends = from.heading +. Sv_ways.Camera_bends.turned motion left in
      let too_far =
        Sv_motion.Recorded_path.wrap (ends -. walk.stretch.ends_facing)
      in
      Sv_ways.Camera_bends.without motion ~deg:too_far left

let started estimate walk ~start moves =
  let stick = Sv_motion.Sent_sticks.stick_at ~ms:0 moves in
  let known =
    Known_on_plane.moved_on estimate walk.known ~to_ms:start ~stick
      ~deg:walk.turn.deg
  in
  { walk with known }

let sent estimate { turn; _ } ~start moves =
  Estimate.sent estimate
    {
      asked_ms = Option.value turn.asked_ms ~default:start;
      from_ms = start;
      moves = Stick_turns.turned_moves turn.deg moves;
    }

let first_moving moves =
  List.find_opt (Fun.negate Walk_stands.stands) moves
  |> Option.fold ~none:(0., 0.)
       ~some:(fun (m : Sv_rules.Walk_args.stick_move) -> (m.x, m.y))

let restarted line = Sv_motion.Walk_pose.restarted (Line.pose line)

let turned_away walk ~t_ms =
  Dodge_ground.dodges walk.known ~t_ms || Sv_avoid.Wall_turn.turning walk.wall

let keeps_turned batch walk ~at_ms =
  let ran_ms = int_of_float (at_ms -. batch.began_ms) in
  turned_away walk ~t_ms:at_ms
  && Stick_turns.pushed (Sv_motion.Sent_sticks.stick_at ~ms:ran_ms batch.sent)

let kept_turn batch walk ~at_ms =
  if keeps_turned batch walk ~at_ms then walk.turn.deg else 0.

let onto_way batch walk ~at_ms ~turn_due parts (laid : Sv_ways.Path_sticks.laid)
    =
  let before = walk.known.walk in
  let line = Line.onto before ~stick:(first_moving laid.moves) laid.line in
  let keeps_turned = keeps_turned batch walk ~at_ms
  and held = if turn_due then walk.turn.want else walk.turn.deg in
  let same_way =
    Sv_motion.Recorded_path.wrap (held +. restarted before -. restarted line)
  in
  {
    walk with
    known = Known_on_plane.with_walk walk.known line;
    turn =
      Batch_turn.onto_way walk.turn
        ~deg:(if keeps_turned then same_way else 0.)
        ~off_its_way:(keeps_turned || Planned.away walk.known.plan)
        ~at_ms ~turn_due;
    stretch = Stretch_progress.start parts ~ends_facing:laid.ends_facing;
  }

(* A dodge held on past the line's end leaves that end behind: a run back to it
   would go where the camera does not look, for a point nothing needs. *)
let beside_deg = 90.
let past_end line = Float.abs (Line.to_end line) > beside_deg

(* A walk on its own way has no detour to finish: its place falls short only
   where no picture was read, as when a door takes the player. *)
let tail_ms { known = { walk = line; _ }; turn; stretch; _ } ~left =
  let need = int_of_float (Line.to_end_ms line) in
  if
    turn.off_its_way
    && (not (past_end line))
    && need - left >= Stretch_progress.min_tail_ms
    && stretch.tail_left >= Stretch_progress.min_tail_ms
  then Some (min need stretch.tail_left)
  else None

let tail_due estimate walk ~left =
  (not walk.stretch.parts.standing)
  && left <= swap_ms estimate
  && Option.is_some (tail_ms walk ~left)

(* On past the Pokémon still being passed: the way to the line's end may lead at
   it. *)
let tail walk ~ms =
  let passes =
    Planned.dodging walk.known.plan || Sv_avoid.Wall_turn.turning walk.wall
  in
  let deg = if passes then walk.turn.deg else Line.to_end walk.known.walk in
  {
    walk with
    turn = Batch_turn.by walk.turn ~deg;
    stretch = Stretch_progress.into_tail walk.stretch ~ms;
  }

let onto_stands walk =
  {
    walk with
    known =
      Known_on_plane.with_plan walk.known (Planned.standing walk.known.plan);
    turn = Batch_turn.by walk.turn ~deg:0.;
    stretch = Stretch_progress.onto_stands walk.stretch;
  }

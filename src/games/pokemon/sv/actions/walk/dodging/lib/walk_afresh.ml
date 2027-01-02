open Dodge_walk
module Estimate = Sv_place.Walk_estimate

let standing_at estimate ~way ~now line =
  let ground = Option.fold ~none:[] ~some:Next_way.ground way in
  let companions = Option.fold ~none:false ~some:Next_way.companions way in
  let from = Estimate.at estimate ~t_ms:now in
  let delays = Estimate.delays estimate in
  Known_on_plane.start ~companions delays
    (Sv_avoid.Line_place.on_path ~from line)
    ~ground ~at_ms:now

let first estimate ~way parts (laid : Sv_ways.Path_sticks.laid) ~now =
  {
    known = standing_at estimate ~way ~now laid.line;
    ground = Dodge_ground.start;
    wall = Sv_avoid.Wall_turn.start;
    turn = Batch_turn.start;
    stretch = Stretch_progress.start parts ~ends_facing:laid.ends_facing;
    way;
    battles = 0;
  }

(* The Pokémon, the "!" and every turn are forgotten: the game has set the
   camera, or a scene has moved what stood there. The ground beside the walk is
   the caller's to set. *)
let calm_along estimate (laid : Sv_ways.Path_sticks.laid) walk ~now =
  {
    walk with
    known = standing_at estimate ~way:walk.way ~now laid.line;
    turn = Batch_turn.calm walk.turn;
    wall = Sv_avoid.Wall_turn.start;
  }

let rest_from_here estimate batch ~now ~left =
  Sv_motion.Stick_moves.last ~hold_ms:left batch.moves
  |> Way_taken.from_here estimate ~now ~camera:As_it_is

let along_the_rest stretch (laid : Sv_ways.Path_sticks.laid) =
  Stretch_progress.along stretch ~ends_facing:laid.ends_facing

let calm estimate batch walk ~now ~left =
  let laid = rest_from_here estimate batch ~now ~left in
  {
    (calm_along estimate laid walk ~now) with
    ground = batch.ground_before;
    stretch = along_the_rest walk.stretch laid;
  }

let fought estimate laid walk ~stretch ~now =
  {
    (calm_along estimate laid walk ~now) with
    ground = Dodge_ground.start;
    turn = Batch_turn.fought walk.turn ~now;
    stretch;
    battles = walk.battles + 1;
  }

let after_battle estimate batch walk ~now ~left =
  let laid = rest_from_here estimate batch ~now ~left in
  let stretch = along_the_rest walk.stretch laid in
  fought estimate laid walk ~stretch ~now

let after_flee estimate parts (laid : Sv_ways.Path_sticks.laid) walk ~now =
  let stretch = Stretch_progress.start parts ~ends_facing:laid.ends_facing in
  fought estimate laid walk ~stretch ~now

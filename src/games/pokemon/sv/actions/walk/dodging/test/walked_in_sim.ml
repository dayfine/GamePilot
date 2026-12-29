(* A whole walk led by a source of its way, in the simulated overworld. *)
open OUnit2
open Led_walk
module World = Sv_overworld_sim.Sim_world
module Plane = Sv_overworld_sim.Sim_geometry

type walk = {
  batches : Sent.batch list;  (** the last first *)
  world : World.t;
  track : (float * Sv_motion.Goal_walk.pose) list;  (** the last first *)
}

let sent batches = List.fold_left Sent.add Sent.none (List.rev batches)
let step_ms = 100.
let frame_ms = 10.

let pose_in (world : World.t) : Sv_motion.Goal_walk.pose =
  let { World.x; y } = world.player in
  { x; y; heading = world.camera.heading }

(* A move is held for whole frames, and what is left of it for one more. *)
let rec hold world (move : Args.stick_move) ~ms =
  if ms > 0. then (
    World.step world ~left:(move.x, move.y) ~right:move.right_stick
      ~dt_ms:(Float.min ms frame_ms);
    hold world move ~ms:(ms -. frame_ms))

let run_on walk t_ms =
  let moves =
    Sent.between (sent walk.batches) ~from_ms:t_ms ~to_ms:(t_ms +. step_ms)
  in
  let one (move : Args.stick_move) =
    hold walk.world move ~ms:(float_of_int move.hold_ms)
  in
  List.iter one moves;
  { walk with track = (t_ms +. step_ms, pose_in walk.world) :: walk.track }

(* A battle of 10 s, then a second straight ahead from 1.5 beside where a flee
   is counted to set the player down, 3.3 back and 1.2 to the right. *)
let battle_ms = 10_000.

let fought walk ~from_ms =
  let until_ms = from_ms +. battle_ms in
  let world = walk.world in
  let heading = world.camera.heading in
  let back = Plane.scale (-2.3) (Plane.dir heading)
  and right = Plane.scale 2.4 (Plane.dir (Plane.right_of heading)) in
  world.player <- Plane.(add world.player (add back right));
  let ahead = batch ~from_ms:until_ms [ ahead 1_000 ] in
  let batches = ahead :: batch ~from_ms [] :: walk.batches in
  { walk with batches; track = [] }

(* The whole walk, to the end of its way or where [ended] says so. [reads] is told
   of the walk at each step, before the source is. *)
let walked ?battle_at ?(ended = fun _ -> false) world ~opening ~reads t =
  let battle_steps = int_of_float (battle_ms /. step_ms) in
  let rec go walk n =
    let t_ms = step_ms *. float_of_int n in
    if ended walk then walk
    else if Some n = battle_at then
      go (fought walk ~from_ms:t_ms) (n + battle_steps)
    else look walk n t_ms
  and look walk n t_ms =
    let flees = Option.map (( + ) battle_steps) battle_at = Some n in
    let event = if flees then Source.Fled t_ms else picture t_ms in
    reads walk n t_ms;
    match path_on ~batches:(List.rev walk.batches) t event with
    | At_the_end -> walk
    | Give_up why -> assert_failure why
    | Run run ->
        let { moves; worked_out } = laid t run in
        let next = batch ~from_ms:worked_out.start_ms moves in
        go (run_on { walk with batches = next :: walk.batches } t_ms) (n + 1)
    | Nothing_new | Unknown _ -> go (run_on walk t_ms) (n + 1)
  in
  go { batches = [ batch opening ]; world; track = [] } 0

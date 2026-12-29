module Estimate = Sv_place.Walk_estimate
module Path = Sv_ways.Planned_path
module Sent_sticks = Sv_motion.Sent_sticks

(* How far the camera turns, to either side. *)
let turns motion (laid : Sv_ways.Path_sticks.laid) =
  List.fold_left
    (fun deg move ->
      deg +. Float.abs (Sv_ways.Camera_bends.turned motion [ move ]))
    0. laid.moves

(* So many more than planned lead the player back or round. *)
let far_more_deg = 90.

let along motion ~before ~camera (path : Path.t)
    (here : Sv_motion.Goal_walk.pose) =
  let left = Path.rest_from path { x = here.x; y = here.y } in
  let from_player =
    Sv_ways.Path_sticks.lay motion ~before ~camera { left with from = here }
  and as_planned = Sv_ways.Path_sticks.lay motion ~before ~camera path in
  if
    from_player.moves = []
    || turns motion from_player > turns motion as_planned +. far_more_deg
  then as_planned
  else from_player

(* A given stretch keeps its own line, from where it was worked out to begin. *)
let given estimate ~at_ms ~camera ~(worked_out : Way_source.worked_out) moves =
  let parts, runs = Walk_stands.then_waits moves in
  let { Way_source.asked_ms; start_ms } = worked_out in
  let from = Estimate.reckoned estimate ~asked_ms ~start_ms ~now_ms:at_ms
  and before =
    let sent = Sent_sticks.asked_by (Estimate.sticks estimate) asked_ms in
    Sent_sticks.left_until sent start_ms
  in
  ( parts,
    Sv_ways.Path_sticks.of_sticks (Estimate.motion estimate) ~before ~camera
      ~from runs )

let laid_along estimate ~before ~camera ~starts_ms path =
  let here = Estimate.at estimate ~t_ms:starts_ms in
  let laid = along (Estimate.motion estimate) ~before ~camera path here in
  let parts, moves = Walk_stands.then_waits laid.moves in
  (parts, { laid with moves })

let on_the_run estimate ~at_ms ~starts_ms ~turned ~camera (run : Way_source.run)
    =
  match run.stretch with
  | Moves moves ->
      given estimate ~at_ms ~camera ~worked_out:run.worked_out moves
  | Path path ->
      let sent = Estimate.sticks estimate in
      let before =
        Sent_sticks.left_until sent starts_ms
        |> Sv_avoid.Line_place.turned (-.turned)
      in
      laid_along estimate ~before ~camera ~starts_ms path

let stood = (0., 0.)

let from_here estimate ~now ~camera moves =
  let from = Estimate.at estimate ~t_ms:now in
  Sv_ways.Path_sticks.of_sticks (Estimate.motion estimate) ~before:stood ~camera
    ~from moves

let from_a_stand estimate ~now ~camera : Way_source.stretch -> _ = function
  | Moves moves ->
      let parts, runs = Walk_stands.then_waits moves in
      (parts, from_here estimate ~now ~camera runs)
  | Path path -> laid_along estimate ~before:stood ~camera ~starts_ms:now path

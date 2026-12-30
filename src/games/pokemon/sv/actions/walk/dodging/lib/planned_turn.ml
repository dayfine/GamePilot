open Dodge_walk
open Stick_turns
module Estimate = Sv_place.Walk_estimate

let asks_for walk deg = { walk with turn = Batch_turn.wants walk.turn deg }

let ground walk ~room : Sv_avoid.Planned_dodge.ground =
  { room; rocks = []; known = walk.known.ground }

(* The planned dodge, if one asks for a turn. *)
let dodge_turn walk ~room ~t_ms =
  Sv_avoid.Planned_dodge.turn walk.known.plan ~ground:(ground walk ~room)
    ~walk:walk.known.walk ~t_ms

(* The planned dodge, else the walk's own way. *)
let want walk ~room ~t_ms =
  match dodge_turn walk ~room ~t_ms with
  | Some deg -> deg
  | None ->
      Sv_avoid.Planned_dodge.own_turn walk.known.plan
        ~ground:(ground walk ~room) ~walk:walk.known.walk

let read walk ~room ~t_ms ~stick (things : Sv_avoid.Things_seen.t) =
  let known = walk.known in
  let plan =
    Sv_avoid.Planned_dodge.seen known.plan ~ground:(ground walk ~room)
      ~walk:known.walk ~t_ms ~stick ~held:walk.turn.deg things
  in
  let walk = { walk with known = Known_on_plane.with_plan known plan } in
  asks_for walk (want walk ~room ~t_ms)

(* A turn being held still ends with its room before the sticks start: that
   takes no picture, only the walk's place. *)
let keep_to_room walk ~room ~t_ms =
  Option.fold ~none:walk ~some:(asks_for walk) (dodge_turn walk ~room ~t_ms)

let between_looks walk ~began_ms ~room ~t_ms =
  if t_ms < began_ms then keep_to_room walk ~room ~t_ms
  else
    Dodge_ground.turn walk.ground walk.known ~began_ms ~t_ms
      ~want:(want walk ~room ~t_ms)
    |> asks_for walk

let past_room walk ~room =
  Sv_avoid.Planned_dodge.out_of_room walk.known.plan ~ground:(ground walk ~room)
    ~walk:walk.known.walk ~held:walk.turn.deg

(* The dodge steers when it asks for a turn: one that finds the way ahead free
   leaves the walk on its own sticks. *)
let dodge_steers walk ~t_ms =
  walk.turn.want <> 0. && Dodge_ground.dodges walk.known ~t_ms

(* How many ms of the stretch's runs are used up at the frame: running to the
   side uses up less of them than its time. *)
let recording_ms batch walk ~t_ms =
  let ms = t_ms -. batch.began_ms in
  float_of_int walk.stretch.played_ms
  +. Sv_avoid.Line_place.progress ~deg:walk.turn.deg ~ms

(* What is left of the runs, as a line from where the player is. It begins as if
   the unturned stick had been held up to now: that is the way to go on, not the
   one the turn from the rock ran. *)
let laid_from_the_player estimate batch walk ~stick ~t_ms =
  let played = recording_ms batch walk ~t_ms in
  let hold_ms = walk.stretch.parts.runs_ms - int_of_float played in
  let motion = Estimate.motion estimate and pose = Estimate.at estimate ~t_ms in
  Sv_motion.Stick_moves.last ~hold_ms batch.sent
  |> Sv_motion.Motion.line motion ~before:stick pose
  |> Sv_avoid.Line_place.laid walk.known.walk
  |> Known_on_plane.with_walk walk.known

(* The ground's motion is read between two pictures up to 300 ms apart, and the
   time a picture shows the sticks of is known to about 100 ms. Another 100 ms
   further back, a camera that often swings leaves too few pictures to tell. *)
let between_pictures_ms = 300.
let shown_within_ms = 100.
let still_camera_deg = 0.3

let camera_turns estimate ~t_ms =
  let heading ms =
    (Estimate.at estimate ~t_ms:(Estimate.shown_ms estimate ms)).heading
  in
  let shown = heading t_ms in
  let off ms =
    Float.abs (Sv_rules.Goal_route.wrap (heading (t_ms +. ms) -. shown))
  in
  Float.max (off (-.between_pictures_ms)) (off shown_within_ms)
  > still_camera_deg

(* A dodge's turn goes first. After the turn from the rock the walk goes on from
   where the player is: its old line leads to the rock again. *)
let from_wall estimate batch walk ~t_ms ~stick bands =
  let steering : Sv_avoid.Turn_from_wall.steering =
    if not (pushed stick) then Elsewhere
    else if dodge_steers walk ~t_ms then Dodge
    else Own
  in
  let turning = Sv_avoid.Wall_turn.turning walk.wall in
  let restarted =
    Sv_motion.Walk_pose.restarted (Sv_avoid.Line_place.pose walk.known.walk)
  in
  let wall =
    Sv_avoid.Wall_turn.look walk.wall (Asked_way.beside walk) ~restarted ~t_ms
      ~camera_turns:(camera_turns estimate ~t_ms)
      steering bands
  in
  let walk = { walk with wall } in
  match Sv_avoid.Wall_turn.deg wall ~restarted with
  | Some deg -> asks_for walk deg
  | None when turning ->
      let known = laid_from_the_player estimate batch walk ~stick ~t_ms in
      let walk = { walk with known } in
      if steering = Own then asks_for walk 0. else walk
  | None -> walk

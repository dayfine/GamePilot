module Args = Sv_rules.Walk_args

(* The camera answers the right stick this much sooner than the player the
   left. *)
let walk_lag_ms = 100.
let step_ms = 5.
let ms_per_s = 1000.
let half_turn = 180.

(* Pushed this little along an axis, the left stick counts as not pushed along
   it; pushed further than [runs_from] in all, the player runs. *)
let dead_zone = 0.105
let runs_from = 0.3
let radians deg = deg *. Float.pi /. half_turn

let rec sticks_at (moves : Args.stick_move list) ms =
  match moves with
  | [] -> None
  | move :: rest ->
      let held = float_of_int move.hold_ms in
      if ms < held then Some move else sticks_at rest (ms -. held)

let left_stick ~before moves ms =
  if ms < 0. then before
  else
    match sticks_at moves ms with
    | Some move -> (move.x, move.y)
    | None -> (0., 0.)

let counted push = if Float.abs push > dead_zone then push else 0.

let turned moves ms =
  match sticks_at moves ms with
  | Some { right_stick = push, _; _ } ->
      push *. Sv_rules.Camera_turn.deg_per_ms *. step_ms
  | None -> 0.

let step ~before moves (pose : Goal_walk.pose) ms : Goal_walk.pose =
  let heading = pose.heading +. turned moves ms in
  let x, y = left_stick ~before moves (ms -. walk_lag_ms) in
  let side = counted x and ahead = counted y in
  if Float.hypot side ahead <= runs_from then { pose with heading }
  else
    let way = radians heading +. Float.atan2 side ahead in
    let far = step_ms /. ms_per_s in
    { x = pose.x +. (far *. sin way); y = pose.y +. (far *. cos way); heading }

let after ~before pose (moves : Args.stick_move list) =
  let total = List.fold_left (fun ms m -> ms + m.Args.hold_ms) 0 moves in
  let steps = Float.to_int (Float.round (float_of_int total /. step_ms)) in
  let middle k = (float_of_int k +. 0.5) *. step_ms in
  let ended =
    Seq.fold_left
      (fun pose k -> step ~before moves pose (middle k))
      pose
      (Seq.take steps (Seq.ints 0))
  in
  { ended with heading = Sv_rules.Goal_route.wrap ended.heading }

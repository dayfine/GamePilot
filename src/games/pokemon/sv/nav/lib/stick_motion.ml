module Args = Sv_rules.Walk_args

(* The camera answers the right stick this much sooner than the player the
   left. No measurement on record. *)
let walk_lag_ms = 100.
let step_ms = 5.
let ms_per_s = 1000.
let half_turn = 180.

(* Pushed this little along an axis, the left stick counts as not pushed along
   it. A measured figure: beside a full push ahead, a side push of .10 runs
   straight and one of .11 at its own angle. *)
let dead_zone = 0.105

(* Pushed further than this in all, the player runs. Assumed. *)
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

(* The rate is measured. The 15 ms a press under 100 ms loses is left out: that
   was measured standing still, not on a push within a run, so a turn of one or
   two frames may come out up to half a frame short. *)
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
    (* One pace everywhere is assumed: some walks in Area Zero were 2 to 10%
       slower. *)
    let far = step_ms /. ms_per_s in
    { x = pose.x +. (far *. sin way); y = pose.y +. (far *. cos way); heading }

let poses ~before pose (moves : Args.stick_move list) =
  let total = List.fold_left (fun ms m -> ms + m.Args.hold_ms) 0 moves in
  let steps = Float.to_int (Float.round (float_of_int total /. step_ms)) in
  let middle k = (float_of_int k +. 0.5) *. step_ms in
  Seq.scan
    (fun pose k -> step ~before moves pose (middle k))
    pose
    (Seq.take steps (Seq.ints 0))

let wrapped (pose : Goal_walk.pose) =
  { pose with heading = Sv_rules.Goal_route.wrap pose.heading }

let after ~before pose moves =
  wrapped (Seq.fold_left (fun _ pose -> pose) pose (poses ~before pose moves))

let along ~before ~every_ms ~for_ms pose moves =
  let steps ms = Float.to_int (Float.round (float_of_int ms /. step_ms)) in
  let each = max 1 (steps every_ms) in
  poses ~before pose moves
  |> Seq.take (steps for_ms + 1)
  |> Seq.zip (Seq.ints 0)
  |> Seq.filter_map (fun (k, pose) ->
         if k mod each = 0 then Some (wrapped pose) else None)
  |> List.of_seq

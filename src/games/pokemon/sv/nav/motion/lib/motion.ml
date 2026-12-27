module Args = Sv_rules.Walk_args

(* How fast a pushed left stick runs the player: the same however far it is
   pushed, or in proportion to the push and no more than a full one. *)
type pace = Full | By_push

type run_figures = {
  lag_ms : float;  (** the run answers the left stick so much later *)
  dead_zone : float;  (** a push this little along an axis is none along it *)
  runs_from : float;  (** pushed so far in all, the player runs *)
  pace : pace;
}

type factor = { down : float; factor : float }
(** How quick the camera tilts when it looks so far down. *)

type camera_figures = {
  turn_deg_per_ms : float;  (** at a full push to the side *)
  tilt_deg_per_ms : float;  (** at a full push up or down, the factor 1 *)
  factors : factor list;  (** by tilt, the highest look first *)
  tilts_from : float;  (** a right stick pushed no more does not tilt it *)
  highest : float;  (** the tilts the camera stops at *)
  lowest : float;
}

(* How a turning camera is followed. *)
type steps = {
  step_ms : float;
  turn_share : float;
      (** a step's run goes by the camera's heading after this share of the
          step's turn *)
}

type t = {
  run : run_figures;
  camera : camera_figures;
  steps : steps;
  nearest_ms : float;
      (** the times at which the sticks change count to the nearest such; 0 for
          exact ones *)
}

(* The turn leaves two things out: a press under 100 ms loses 15 ms when the
   player stands, and a push of .089 or less turns nothing. The tilt is quick
   when level, nearly stopped at its lowest. *)
let camera =
  {
    turn_deg_per_ms = Sv_rules.Camera_turn.deg_per_ms;
    tilt_deg_per_ms = 0.0935;
    factors =
      [
        { down = 12.; factor = 1.5 };
        { down = 24.; factor = 1.0 };
        { down = 36.; factor = 0.6 };
        { down = 45.; factor = 0.1 };
      ];
    tilts_from = 0.095;
    highest = -10.;
    lowest = 43.;
  }

(* On foot a push of this much still leaves the player standing. *)
let still_push = 0.3

(* The dead zone is measured: beside a full push ahead, a side push of .10 runs
   straight and one of .11 at its own angle. The rest is assumed: the lag, that
   the player runs when pushed further than .3, and one pace everywhere. *)
let on_foot =
  {
    run =
      {
        lag_ms = 100.;
        dead_zone = 0.105;
        runs_from = Float.succ still_push;
        pace = Full;
      };
    camera;
    steps = { step_ms = 5.; turn_share = 1. };
    nearest_ms = 5.;
  }

let on_foot_by_push =
  {
    run = { lag_ms = 0.; dead_zone = 0.; runs_from = 0.2; pace = By_push };
    camera;
    steps = { step_ms = 20.; turn_share = 0.5 };
    nearest_ms = 0.;
  }

let ms_per_s = 1000.
let half_turn = 180.
let radians deg = deg *. Float.pi /. half_turn

type run = { pace : float; aside : float }

let run { run = figures; _ } (x, y) =
  let counted push = if Float.abs push > figures.dead_zone then push else 0. in
  let side = counted x and ahead = counted y in
  let push = Float.hypot side ahead in
  let pace =
    if push < figures.runs_from then 0.
    else match figures.pace with Full -> 1. | By_push -> Float.min 1. push
  in
  { pace; aside = Float.atan2 side ahead *. half_turn /. Float.pi }

let turn_rate t push = push *. t.camera.turn_deg_per_ms

let between a b tilt =
  let share = (tilt -. a.down) /. (b.down -. a.down) in
  a.factor +. (share *. (b.factor -. a.factor))

let rec factor_at tilt = function
  | a :: _ when tilt <= a.down -> a.factor
  | a :: (b :: _ as rest) ->
      if tilt < b.down then between a b tilt else factor_at tilt rest
  | [ last ] -> last.factor
  | [] -> 0.

(* Up on the stick looks up. *)
let tilt_rate { camera; _ } push ~tilt =
  -.push *. camera.tilt_deg_per_ms *. factor_at tilt camera.factors

(* Both sticks held for a time, the left one as the player answers it, the right
   one by its push to the side. *)
type held = { ran : run; side : float; ms : float }

let hold t { Goal_walk.x; y; heading } { ran; side; ms } : Goal_walk.pose =
  let turn = turn_rate t side *. ms in
  let way = radians (heading +. (turn *. t.steps.turn_share) +. ran.aside) in
  let far = ran.pace *. ms /. ms_per_s in
  let to_side = sin way and ahead = cos way in
  {
    x = x +. (far *. to_side);
    y = y +. (far *. ahead);
    heading = heading +. turn;
  }

let rec in_steps ({ step_ms; _ } as steps) held =
  if held.side = 0. || held.ms <= step_ms then [ held ]
  else
    { held with ms = step_ms }
    :: in_steps steps { held with ms = held.ms -. step_ms }

(* The left sticks run late beside the right ones. *)
let rec beside lefts rights =
  match (lefts, rights) with
  | (_, ms) :: lefts, _ when ms <= 0. -> beside lefts rights
  | _, (_, ms) :: rights when ms <= 0. -> beside lefts rights
  | (ran, left_ms) :: lefts, (side, right_ms) :: rights ->
      let ms = Float.min left_ms right_ms in
      { ran; side; ms }
      :: beside
           ((ran, left_ms -. ms) :: lefts)
           ((side, right_ms -. ms) :: rights)
  | [], _ | _, [] -> []

(* The moves, each with how long it counts. *)
let timed t moves =
  let counted at_ms =
    if t.nearest_ms = 0. then at_ms
    else Float.round (at_ms /. t.nearest_ms) *. t.nearest_ms
  in
  let add began (m : Args.stick_move) =
    let ended = began +. float_of_int m.hold_ms in
    (ended, (m, counted ended -. counted began))
  in
  snd (List.fold_left_map add 0. moves)

let holds t ~before moves =
  let moves = timed t moves in
  let left ((m : Args.stick_move), ms) = (run t (m.x, m.y), ms)
  and right ((m : Args.stick_move), ms) = (fst m.right_stick, ms) in
  beside
    ((run t before, t.run.lag_ms) :: List.map left moves)
    (List.map right moves)

let wrapped (pose : Goal_walk.pose) =
  { pose with heading = Sv_rules.Goal_route.wrap pose.heading }

let played t pose holds =
  List.fold_left (hold t) pose (List.concat_map (in_steps t.steps) holds)

let pose_after t ~before pose moves =
  wrapped (played t pose (holds t ~before moves))

(* The holds of the first [ms] and those after; none when they end before. *)
let rec split ms = function
  | holds when ms <= 0. -> Some ([], holds)
  | [] -> None
  | first :: rest when first.ms <= ms ->
      split (ms -. first.ms) rest
      |> Option.map (fun (played, left) -> (first :: played, left))
  | first :: rest ->
      Some ([ { first with ms } ], { first with ms = first.ms -. ms } :: rest)

let along t ~before ~every_ms ~for_ms pose moves =
  let every_ms = max 1 every_ms in
  let rec from pose holds left =
    let next =
      if left <= 0 then None else split (float_of_int every_ms) holds
    in
    let on =
      match next with
      | None -> []
      | Some (first, rest) -> from (played t pose first) rest (left - 1)
    in
    wrapped pose :: on
  in
  from pose (holds t ~before moves) (for_ms / every_ms)

let line t ~before (pose : Goal_walk.pose) moves =
  List.concat_map (in_steps t.steps) (holds t ~before moves)
  |> List.to_seq
  |> Seq.scan (hold t) pose
  |> Seq.map (fun { Goal_walk.x; y; _ } -> (y, x))
  |> List.of_seq
  |> Recorded_path.of_points ~heading:pose.heading

type span = { from_ms : float; until_ms : float }

(* The right sticks held in the span, each with how long. *)
let within (moves : Args.stick_move list) { from_ms; until_ms } =
  let add began (m : Args.stick_move) =
    let ended = began +. float_of_int m.hold_ms in
    let ms = Float.min ended until_ms -. Float.max began from_ms in
    (ended, (m.right_stick, Float.max 0. ms))
  in
  snd (List.fold_left_map add 0. moves)

let turned t moves span =
  List.fold_left
    (fun sum ((side, _), ms) -> sum +. (turn_rate t side *. ms))
    0. (within moves span)

(* A tilting camera's rate is looked up anew after each such step. *)
let tilt_step_ms = 20.

let rec tilt_after t push ms tilt =
  if push = 0. || ms <= 0. then tilt
  else
    let by = tilt_rate t push ~tilt *. Float.min tilt_step_ms ms in
    Float.max t.camera.highest (Float.min t.camera.lowest (tilt +. by))
    |> tilt_after t push (ms -. tilt_step_ms)

let tilted t moves span ~tilt =
  let after tilt ((side, up), ms) =
    let answered = Float.hypot side up > t.camera.tilts_from in
    if answered then tilt_after t up ms tilt else tilt
  in
  List.fold_left after tilt (within moves span) -. tilt

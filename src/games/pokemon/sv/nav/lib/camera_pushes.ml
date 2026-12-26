module Args = Sv_rules.Walk_args

type span = { from_ms : float; until_ms : float }
type camera_change = { turn : float; tilt : float; tilt_now : float }

(* A right stick pushed no further than this in all does not turn the camera.
   Between .089, which does nothing however long it is held, and .102, from
   which the camera turns in proportion. *)
let dead_zone = 0.095

(* Degrees a ms at a full push, where the factor below is 1. Fitted on recorded
   hand drives, and so is the factor. *)
let tilt_deg_per_ms = 0.0935

type measured = { down : float; factor : float }

(* How quick the camera is at each tilt: quick when level, nearly stopped at its
   lowest. *)
let factor_by_tilt =
  [
    { down = 12.; factor = 1.5 };
    { down = 24.; factor = 1.0 };
    { down = 36.; factor = 0.6 };
    { down = 45.; factor = 0.1 };
  ]

let between a b tilt =
  let share = (tilt -. a.down) /. (b.down -. a.down) in
  a.factor +. (share *. (b.factor -. a.factor))

let factor_at tilt =
  let rec look = function
    | a :: _ when tilt <= a.down -> a.factor
    | a :: (b :: _ as rest) ->
        if tilt < b.down then between a b tilt else look rest
    | [ last ] -> last.factor
    | [] -> 0.
  in
  look factor_by_tilt

(* Up on the stick looks up. *)
let tilt_rate push tilt = -.push *. tilt_deg_per_ms *. factor_at tilt
let turn_rate push = push *. Sv_rules.Camera_turn.deg_per_ms
let answered (x, y) = if Float.hypot x y > dead_zone then (x, y) else (0., 0.)

let answered_only (move : Args.stick_move) =
  { move with right_stick = answered move.right_stick }

let turned moves { from_ms; until_ms } =
  Recorded_path.camera_turn
    (List.map answered_only moves)
    ~from_ms ~to_ms:until_ms

(* The rate of each push, for as much of it as lies within the span. *)
let tilted moves span ~tilt =
  let add (sum, began) (move : Args.stick_move) =
    let ended = began +. float_of_int move.hold_ms in
    let within =
      Float.min ended span.until_ms -. Float.max began span.from_ms
    in
    let rate = tilt_rate (snd (answered move.right_stick)) tilt in
    (sum +. (rate *. Float.max 0. within), ended)
  in
  fst (List.fold_left add (0., 0.) moves)

(* A gentle push, well clear of the dead zone: about 31 degrees a second to the
   side. *)
let push = 0.35
let least_push_ms = 20

let ahead right_stick hold_ms : Args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let tilt_push_ms ~tilt ~tilt_now =
  Float.to_int (Float.round (Float.abs (tilt /. tilt_rate push tilt_now)))

let rec push_over y ms : Args.stick_move list -> Args.stick_move list = function
  | m :: rest when ms > 0 && m.right_stick = (0., 0.) && (m.x, m.y) <> (0., 0.)
    ->
      let hold_ms = min ms m.hold_ms in
      let pushed = { m with right_stick = (0., y); hold_ms } in
      let after = { m with hold_ms = m.hold_ms - hold_ms } in
      let rest = push_over y (ms - hold_ms) rest in
      if after.hold_ms > 0 then pushed :: after :: rest else pushed :: rest
  | m :: rest -> m :: push_over y ms rest
  | [] -> []

let tilt_while_running moves ~tilt ~tilt_now =
  let ms = tilt_push_ms ~tilt ~tilt_now in
  if ms < least_push_ms then moves
  else push_over (Float.copy_sign push (-.tilt)) ms moves

let while_running change ~run_ms =
  let turn_ms = Float.abs change.turn /. turn_rate push in
  let tilt_ms = Float.abs (change.tilt /. tilt_rate push change.tilt_now) in
  let x = Float.copy_sign push change.turn in
  let y = Float.copy_sign push (-.change.tilt) in
  let both = Float.min turn_ms tilt_ms in
  let whole ms = Float.to_int (Float.round ms) in
  let pushes =
    [
      ahead (x, y) (whole both);
      ahead (x, 0.) (whole (turn_ms -. both));
      ahead (0., y) (whole (tilt_ms -. both));
    ]
    |> List.filter (fun (m : Args.stick_move) -> m.hold_ms >= least_push_ms)
  in
  let pushed =
    List.fold_left (fun ms (m : Args.stick_move) -> ms + m.hold_ms) 0 pushes
  in
  let left = whole run_ms - pushed in
  if left > 0 then pushes @ [ ahead (0., 0.) left ] else pushes

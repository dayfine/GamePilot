module R = Sv_rules.Goal_route

type pose = { x : float; y : float; heading : float }
type straight_end = Ran_out | Fled of { ran_ms : float } | Stopped

type game_steps = {
  turn_camera : deg:float -> unit;
  run_straight : hold_ms:int -> (straight_end, Engine_run.Failure.cause) result;
  fix_place : prior:R.point -> radius:float -> Landmark_fix.fix option;
  approach : unit -> (unit, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind

(* A battle's push measured 1 to 3 s; the straight's own drift on top. *)
let fled_radius = 5.
let most_battles = 5
let ms_per_s = 1000.
let half_turn = 180.

(* A turn this small is left to the dodge's way back. *)
let least_turn_deg = 2.
let point_of (p : pose) = { R.x = p.x; y = p.y }

let ran_along (p : pose) target ~ran_ms =
  let d = R.distance (point_of p) target in
  let s = Float.min d (ran_ms /. ms_per_s) in
  let h = R.bearing (point_of p) target *. Float.pi /. half_turn in
  { p with x = p.x +. (s *. sin h); y = p.y +. (s *. cos h) }

type walk = { pose : pose; spent_ms : float; battles : int; doubt : bool }

let point_text (p : R.point) = Printf.sprintf "(%.1f, %.1f)" p.x p.y

let not_reached steps (g : R.t) (w : walk) =
  steps.failed "goal_not_reached"
    (Printf.sprintf
       "ran %.1f s, the limit %.1f s, and is at (%.1f, %.1f) believed, %.1f s \
        from the goal %s."
       (w.spent_ms /. ms_per_s)
       (R.time_limit_ms g /. ms_per_s)
       w.pose.x w.pose.y
       (R.distance (point_of w.pose) g.goal)
       (point_text g.goal))

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf "%d wild battles cut the goal walk." most_battles)

(* A fled battle: as far along as it ran, then fixed from the landmarks. *)
let after_flee steps (w : walk) target ~ran_ms =
  let believed = ran_along w.pose target ~ran_ms in
  let pose =
    match steps.fix_place ~prior:(point_of believed) ~radius:fled_radius with
    | Some f -> { x = f.x; y = f.y; heading = f.heading }
    | None ->
        steps.log
          "goal walk: no landmark fix; going on from where the sticks put us.";
        believed
  in
  {
    pose;
    spent_ms = w.spent_ms +. ran_ms;
    battles = w.battles + 1;
    doubt = true;
  }

let face steps (w : walk) target =
  let want = R.bearing (point_of w.pose) target in
  let turn = R.wrap (want -. w.pose.heading) in
  if Float.abs turn >= least_turn_deg then steps.turn_camera ~deg:turn;
  { w with pose = { w.pose with heading = want } }

(* A fix after a flee may be off by a second or more along the far
   landmarks' range: at the goal the near ones place the walk again. *)
let recheck_radius = 3.

let rec walk_to steps (g : R.t) (w : walk) = function
  | [] when w.doubt -> recheck steps g { w with doubt = false }
  | [] -> Ok w
  | target :: rest ->
      let d = R.distance (point_of w.pose) target in
      if d <= g.within then walk_to steps g w rest
      else if w.spent_ms > R.time_limit_ms g then Error (not_reached steps g w)
      else straight steps g (face steps w target) target rest ~d

and straight steps g w target rest ~d =
  steps.log
    (Printf.sprintf
       "goal walk: from (%.1f, %.1f) to %s, %.1f s at heading %.0f deg."
       w.pose.x w.pose.y (point_text target) d w.pose.heading);
  let hold_ms = int_of_float (d *. ms_per_s) in
  let* ended = steps.run_straight ~hold_ms in
  match ended with
  | Ran_out ->
      let pose = { w.pose with x = target.x; y = target.y } in
      walk_to steps g
        { w with pose; spent_ms = w.spent_ms +. float_of_int hold_ms }
        rest
  | Stopped -> Ok w
  | Fled _ when w.battles + 1 >= most_battles -> Error (too_many_battles steps)
  | Fled { ran_ms } ->
      walk_to steps g (after_flee steps w target ~ran_ms) (target :: rest)

and recheck steps g w =
  match steps.fix_place ~prior:(point_of w.pose) ~radius:recheck_radius with
  | Some f ->
      let pose = { x = f.x; y = f.y; heading = f.heading } in
      steps.log
        (Printf.sprintf "goal walk: checked again at the goal, (%.1f, %.1f)."
           f.x f.y);
      walk_to steps g { w with pose } [ g.goal ]
  | None -> Ok w

(* Every walk checks its place at the goal, battle or not: over 99.58's 38 s
   the straights' heading errors leave the walk 1.5 to 3 s off the spot in the
   meadow sim (12 of 50 seeds), past what the spot's pictures bring in. *)
let run steps (g : R.t) =
  let start =
    {
      pose = { x = g.from.x; y = g.from.y; heading = g.from_heading };
      spent_ms = 0.;
      battles = 0;
      doubt = true;
    }
  in
  let* w = walk_to steps g start (g.via @ [ g.goal ]) in
  steps.log
    (Printf.sprintf
       "goal walk: at the goal as reckoned, (%.1f, %.1f), %.1f s running, %d \
        battle(s)."
       w.pose.x w.pose.y (w.spent_ms /. ms_per_s) w.battles);
  let* () = steps.approach () in
  Ok w.pose

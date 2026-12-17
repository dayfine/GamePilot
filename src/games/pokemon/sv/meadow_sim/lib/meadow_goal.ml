module R = Sv_rules.Goal_route
module World = Meadow_world
module Run = Meadow_run
module Goal_walk = Sv_walk.Goal_walk

type sight = {
  min_range : float;
  max_range : float;
  half_view_deg : float;
  hit_rate : float;
  false_rate : float;
  false_deg : float option;
  range_rel_sd : float;
}

let half_view_deg =
  Meadow_geometry.degrees (atan (0.5 /. Sv_rules.Camera_focal.widths))

(* Each straight's heading off the plane's bearing, degrees: the plane's scale
   (1.15 from the door heading) fits 99.47's sticks from 1.12 to 1.18, 2
   degrees on its 60-degree legs. *)
let leg_spread_deg = 2.

(* A picture missed one look in ten; its bearing off by a degree or so. *)
let miss = 0.1
let bearing_sd = 1.

let any_range =
  {
    min_range = 0.;
    max_range = Float.infinity;
    half_view_deg;
    hit_rate = 1. -. miss;
    false_rate = 0.;
    false_deg = None;
    range_rel_sd = 0.1;
  }

type landmark = { mark : R.landmark; truth : World.vec; sight : sight }

(* Keeps the log of a uniform draw finite. *)
let tiny = 1e-9

let gauss rng =
  let u = Float.max tiny (Random.State.float rng 1.)
  and v = Random.State.float rng 1. in
  sqrt (-2. *. log u) *. cos (2. *. Float.pi *. v)

let bearing_to (w : World.t) l =
  R.wrap
    (Meadow_geometry.heading_of (Meadow_geometry.sub l.truth w.player)
    -. w.camera)

let false_reading (w : World.t) s =
  match s.false_deg with
  | Some d -> d
  | None -> Random.State.float w.rng (2. *. half_view_deg) -. half_view_deg

let range_reading (w : World.t) (l : landmark) dist =
  Option.map
    (fun _ ->
      Float.max 1. (dist *. (1. +. (l.sight.range_rel_sd *. gauss w.rng))))
    l.mark.range_s

let false_range (w : World.t) (l : landmark) =
  Option.map
    (fun r_ref -> r_ref *. (0.5 +. Random.State.float w.rng 1.0))
    l.mark.range_s

let in_view (w : World.t) l : Sv_walk.Landmark_fix.sighting option =
  let rel = bearing_to w l and s = l.sight in
  let dist = World.distance w.player l.truth in
  let seen =
    Float.abs rel <= s.half_view_deg
    && dist >= s.min_range && dist <= s.max_range
  in
  if seen && Random.State.float w.rng 1. < s.hit_rate then
    Some
      {
        landmark = l.mark;
        bearing_deg = rel +. (bearing_sd *. gauss w.rng);
        range_s = range_reading w l dist;
      }
  else if s.false_rate > 0. && Random.State.float w.rng 1. < s.false_rate then
    Some
      {
        landmark = l.mark;
        bearing_deg = false_reading w s;
        range_s = false_range w l;
      }
  else None

let read (w : World.t) landmarks () = List.filter_map (in_view w) landmarks
let read_for_test = read
let failed code detail = { Engine_run.Failure.code; detail; repeats = false }

let forward hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let leg_moves ~(camera_yaw : Sv_rules.camera_yaw) ~turn_deg ~hold_ms =
  let turn_ms =
    int_of_float
      (Float.round
         (Sv_rules.Camera_turn.hold_ms ~rate_deg_per_ms:camera_yaw.running
            turn_deg))
  in
  if turn_ms <= 0 || Float.abs turn_deg < 2. then [ forward hold_ms ]
  else
    let turn_hold = min hold_ms turn_ms in
    let rest_hold = max 0 (hold_ms - turn_hold) in
    let rx = if turn_deg > 0. then 1. else -1. in
    let curved = { (forward turn_hold) with right_stick = (rx, 0.) } in
    if rest_hold > 0 then [ curved; forward rest_hold ] else [ curved ]

(* The dodge's straight, a fled battle ending it at once; with [keyframe] the
   walk in to the spot, stopped once its gate holds. *)
let run_straight ?keyframe ~leg_spread_deg (run : Run.run)
    (c : Goal_walk.straight) =
  let w = run.world and d = Run.dodge_steps run in
  let gate = match keyframe with Some _ -> keyframe | None -> c.stop_gate in
  if Option.is_none keyframe then
    w.camera <- w.camera +. Meadow_noise.normal w.rng leg_spread_deg;
  Run.hold_probe run gate;
  let start = w.t_ms and ended = ref (Goal_walk.Ran_out None) in
  let keyframe_hit = ref false in
  let check () =
    let at = w.t_ms in
    match d.check_interrupt () with
    | Ok Sv_walk.Map_walk.Battle_over ->
        ended := Goal_walk.Fled { ran_ms = at -. start };
        Ok Sv_walk.Map_walk.Battle_started
    | r -> r
  in
  let camera_yaw = World.camera_yaw w ~dead_ms:w.cam.press_dead_ms in
  Result.map
    (fun at ->
      if !keyframe_hit then Goal_walk.Stopped
      else
        match !ended with Goal_walk.Ran_out _ -> Goal_walk.Ran_out at | e -> e)
    (Sv_walk.Dodge_sticks.play_reckoned
       { d with check_interrupt = check }
       ~gap:run.avoid ~camera_steer:true ?keyframe:gate ~require_keyframe:false
       ~keyframe_hit ~hazards:c.hazards ~goal_side:c.goal_side ~camera_yaw
       (leg_moves ~camera_yaw ~turn_deg:c.turn_deg ~hold_ms:c.hold_ms))

(* The spot's pictures looked for, standing, once a reading is from after the
   last turn, as the console's approach reads them. *)
let fresh_hits (run : Run.run) gate () =
  Run.wait run Sv_rules.Keyframe_steer.reading_lag_ms;
  Run.read_fresh run gate

let half_turn_deg = 180.
let ms_per_s = 1000.

let advance_pose (cur : Goal_walk.pose) ~hold_ms = function
  | Goal_walk.Ran_out (Some ((along, across), yaw_delta)) ->
      let h = cur.heading *. Float.pi /. half_turn_deg in
      {
        Goal_walk.x = cur.x +. (along *. sin h) +. (across *. cos h);
        y = cur.y +. (along *. cos h) -. (across *. sin h);
        heading = R.wrap (cur.heading +. yaw_delta);
      }
  | Goal_walk.Ran_out None ->
      let h = cur.heading *. Float.pi /. half_turn_deg in
      let s = float_of_int hold_ms /. ms_per_s in
      { cur with x = cur.x +. (s *. sin h); y = cur.y +. (s *. cos h) }
  | Goal_walk.Fled _ | Goal_walk.Stopped -> cur

let approach_walk_in (run : Run.run) (goal : R.t) (pose : Goal_walk.pose ref)
    ~hold_ms =
  let cur = !pose in
  let hazards =
    Sv_walk.Plane_hazards.in_frame goal.hazards ~from:{ R.x = cur.x; y = cur.y }
      ~heading:cur.heading
  in
  Result.map
    (fun ended ->
      pose := advance_pose cur ~hold_ms ended;
      match ended with
      | Goal_walk.Fled _ -> Sv_walk.Goal_approach.Fled
      | Goal_walk.Ran_out _ | Goal_walk.Stopped -> Sv_walk.Goal_approach.Stepped)
    (run_straight ~leg_spread_deg:0. run
       { hold_ms; turn_deg = 0.; hazards; goal_side = 0.; stop_gate = None })

let run_approach ~log (run : Run.run) (goal : R.t) (a : R.approach)
    (p : Goal_walk.pose) =
  let pose = ref p in
  let turn ~deg =
    Run.turn run ~deg;
    pose := { !pose with heading = R.wrap (!pose.heading +. deg) }
  in
  let look = { Sv_rules.Keyframe_gate.references = a.look; frames = 1 } in
  let s : Sv_walk.Goal_approach.game_steps =
    {
      read_hits = fresh_hits run look;
      read_gate = fresh_hits run { a.gate with frames = 1 };
      turn;
      walk_in = approach_walk_in run goal pose;
      failed;
      log;
    }
  in
  Sv_walk.Goal_approach.run s a

let approach ~log (run : Run.run) (goal : R.t) (p : Goal_walk.pose) =
  match goal.approach with
  | Some a when run.pictures <> [] -> run_approach ~log run goal a p
  | _ -> Ok ()

let steps ~log (run : Run.run) ~leg_spread_deg ~landmarks goal :
    Goal_walk.game_steps =
  {
    turn_camera = Run.turn run;
    run_straight = run_straight ~leg_spread_deg run;
    fix_place =
      (fun ~heading_prior ~prior ~radius ->
        Sv_walk.Landmark_fix.look_round ?heading_prior
          { turn = Run.turn run; read = read run.world landmarks; log }
          ~prior ~radius);
    approach = approach ~log run goal;
    failed;
    log;
  }

let play world ~avoid ?pushed ?pictures ?(leg_spread_deg = leg_spread_deg)
    ?(log = ignore) ~landmarks goal =
  let run = Run.start world ~avoid ~fled_camera:true ?pushed ?pictures () in
  let log line = log (world, line) in
  run.dodge_log <- log;
  let failure =
    match
      Goal_walk.run (steps ~log run ~leg_spread_deg ~landmarks goal) goal
    with
    | Ok _ -> None
    | Error c -> Some (c.code ^ " " ^ c.detail)
  in
  Run.outcome run failure

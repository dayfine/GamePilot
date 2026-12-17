module R = Sv_rules.Goal_route
module G = Sv_rules.Keyframe_gate
module W = Walk_and_talk_steps

let forward hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let turn_ms deg =
  let raw =
    Sv_rules.Camera_turn.hold_ms ~rate_deg_per_ms:Sv_rules.camera_yaw.standing
      deg
  in
  int_of_float (Float.round raw)

let turn_camera steps ~deg =
  let hold_ms = turn_ms deg in
  if hold_ms > 0 then
    W.turn_camera steps ~x:(if deg > 0. then 1. else -1.) ~hold_ms

let unexpected_dialog (s : Dodge_sticks.game_steps) =
  s.failed "unexpected_dialog"
    "a dialog cut the goal walk: a fall's warp back, or a talk the plan does \
     not expect."

(* The dodge's steps, a fled battle recorded and ended at once: the goal walk
   fixes its place before it goes on. *)
let straight_steps steps ~name ~by ~until ~wild ?keyframe ended =
  let s = W.dodge_sticks_steps steps ?keyframe ~name ~by ~until ~wild () in
  let start = steps.now () in
  let check () =
    let at = steps.now () in
    match s.check_interrupt () with
    | Ok Map_walk.Battle_over ->
        ended := Goal_walk.Fled { ran_ms = at -. start };
        Ok Map_walk.Battle_started
    | Ok Talk_started -> Error (unexpected_dialog s)
    | Ok Battle_started ->
        ended := Stopped;
        Ok Map_walk.Battle_started
    | r -> r
  in
  { s with check_interrupt = check }

let run_straight steps ~name ~by ~until ~wild (c : Goal_walk.straight) =
  let ended = ref (Goal_walk.Ran_out None) in
  Result.map
    (fun at ->
      match !ended with Goal_walk.Ran_out _ -> Goal_walk.Ran_out at | e -> e)
    (Dodge_sticks.play_reckoned
       (straight_steps steps ~name ~by ~until ~wild ended)
       ~gap:true ~hazards:c.hazards ~goal_side:c.goal_side
       [ forward c.hold_ms ])

let landmark_gate (g : R.t) =
  {
    G.references = List.map (fun (l : R.landmark) -> l.reference) g.landmarks;
    frames = 1;
  }

let half_turn_deg = 180.
let radians_per_degree = Float.pi /. half_turn_deg

(* The landmark at [at_deg] in a full-frame picture lands, in the frame, at its
   place there less the fit's shift, over its scale: (u - dx) / scale. *)
let bearing ((l : R.landmark), (h : G.hit)) =
  if not (G.reference_holds l.reference h) then None
  else if h.scale <= 0. then Some (l, l.at_deg -. G.yaw_deg h)
  else
    let u = Float.tan (l.at_deg *. radians_per_degree) in
    let v = (u -. (h.dx /. G.focal_widths)) /. h.scale in
    Some (l, Float.atan v /. radians_per_degree)

(* The landmarks whose pictures hold, each at its bearing right of the
   camera. *)
let fresh_hits steps gate () =
  Sv_actions.Story_input.wait steps.W.submit
    (int_of_float Sv_rules.Keyframe_steer.reading_lag_ms);
  W.read_keyframe_hits steps gate ()

let read_landmarks steps (g : R.t) () =
  match fresh_hits steps (landmark_gate g) () with
  | Some hits when List.length hits = List.length g.landmarks ->
      List.filter_map bearing (List.combine g.landmarks hits)
  | _ -> []

let fix_place steps ~name (g : R.t) ~prior ~radius =
  if g.landmarks = [] then None
  else
    Landmark_fix.look_round
      {
        turn = turn_camera steps;
        read = read_landmarks steps g;
        log = W.log steps ~name;
      }
      ~prior ~radius

let walk_in steps ~name ~by ~until ~wild ~hold_ms =
  Result.map ignore
    (run_straight steps ~name ~by ~until ~wild
       { hold_ms; hazards = Plane_hazards.none; goal_side = 0. })

let approach_steps steps ~name ~by ~until ~wild (a : R.approach) :
    Goal_approach.game_steps =
  {
    read_hits = fresh_hits steps { G.references = a.look; frames = 1 };
    read_gate = fresh_hits steps { a.gate with frames = 1 };
    turn = turn_camera steps;
    walk_in = walk_in steps ~name ~by ~until ~wild;
    failed = W.failed ~name;
    log = W.log steps ~name;
  }

let approach steps ~name ~by ~until ~wild (g : R.t) () =
  match g.approach with
  | None -> Ok ()
  | Some a ->
      Goal_approach.run (approach_steps steps ~name ~by ~until ~wild a) a

let make steps ~name ~by ~until ~wild g : Goal_walk.game_steps =
  {
    turn_camera = turn_camera steps;
    run_straight = run_straight steps ~name ~by ~until ~wild;
    fix_place = fix_place steps ~name g;
    approach = approach steps ~name ~by ~until ~wild g;
    failed = W.failed ~name;
    log = W.log steps ~name;
  }

let play steps ~name ~by ~until ~wild = function
  | None -> Ok ()
  | Some g ->
      Result.map ignore (Goal_walk.run (make steps ~name ~by ~until ~wild g) g)

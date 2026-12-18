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
let straight_steps steps ~name ~by ~until ~wild ~no_dialog ?keyframe ended =
  let s = W.dodge_sticks_steps steps ?keyframe ~name ~by ~until ~wild () in
  let start = steps.now () in
  let check () =
    let at = steps.now () in
    match s.check_interrupt () with
    | Ok Map_walk.Battle_over ->
        ended := Goal_walk.Fled { ran_ms = at -. start };
        Ok Map_walk.Battle_started
    | Ok Talk_started when no_dialog -> Error (unexpected_dialog s)
    | Ok Talk_started ->
        ended := Stopped;
        Ok Map_walk.Talk_started
    | Ok Battle_started ->
        ended := Stopped;
        Ok Map_walk.Battle_started
    | r -> r
  in
  { s with check_interrupt = check }

let finish_straight steps (s : Dodge_sticks.game_steps) ~keyframe_hit ~ended at
    =
  if !keyframe_hit then Ok Goal_walk.Stopped
  else
    match !ended with
    | Goal_walk.Ran_out _ when not (steps.W.read_screen ()).overworld ->
        Result.map
          (fun (_ : Map_walk.interrupt) ->
            match !ended with
            | Goal_walk.Ran_out _ -> Goal_walk.Ran_out at
            | e -> e)
          (s.check_interrupt ())
    | Goal_walk.Ran_out _ -> Ok (Goal_walk.Ran_out at)
    | e -> Ok e

let run_straight steps ~name ~by ~until ~wild ~dodge_pokemon ~no_dialog
    (c : Goal_walk.straight) =
  let ended = ref (Goal_walk.Ran_out None) in
  let keyframe_hit = ref false in
  let s =
    straight_steps steps ~name ~by ~until ~wild ~no_dialog ?keyframe:c.stop_gate
      ended
  in
  Result.bind
    (Dodge_sticks.play_reckoned s ~gap:dodge_pokemon ~camera_steer:true
       ?keyframe:c.stop_gate ~require_keyframe:false ~keyframe_hit
       ~hazards:c.hazards ~goal_side:c.goal_side ~camera_yaw:Sv_rules.camera_yaw
       (leg_moves ~camera_yaw:Sv_rules.camera_yaw ~turn_deg:c.turn_deg
          ~hold_ms:c.hold_ms))
    (finish_straight steps s ~keyframe_hit ~ended)

let landmark_gate (g : R.t) =
  {
    G.references = List.map (fun (l : R.landmark) -> l.reference) g.landmarks;
    frames = 1;
  }

let half_turn_deg = 180.
let ms_per_s = 1000.
let radians_per_degree = Float.pi /. half_turn_deg

(* The landmark at [at_deg] in a full-frame picture lands, in the frame, at its
   place there less the fit's shift, over its scale: (u - dx) / scale. *)
let bearing ((l : R.landmark), (h : G.hit)) : Landmark_fix.sighting option =
  if not (G.reference_holds l.reference h) then None
  else if h.scale <= 0. then
    Some { landmark = l; bearing_deg = l.at_deg -. G.yaw_deg h; range_s = None }
  else
    let u = Float.tan (l.at_deg *. radians_per_degree) in
    let v = (u -. (h.dx /. G.focal_widths)) /. h.scale in
    let range_s = Option.map (fun r -> r *. h.scale) l.range_s in
    Some
      {
        landmark = l;
        bearing_deg = Float.atan v /. radians_per_degree;
        range_s;
      }

let pitch_top_ms = 1200
let pitch_down_ms = 620
let pitch_settle_ms = 200

(* Reset camera pitch to the walking horizon (without changing yaw) after a
   wild battle, which can leave the camera pointing straight down at the grass. *)
let level_pitch steps =
  match (Wire.stick 0. 1., Wire.stick 0. (-1.)) with
  | Ok up, Ok down ->
      steps.W.submit
        [
          Wire.press ~right_stick:up ~hold_ms:pitch_top_ms ~cooldown_ms:100 [];
          Wire.press ~right_stick:down ~hold_ms:pitch_down_ms
            ~cooldown_ms:pitch_settle_ms [];
        ]
  | _ -> ()

let flee_if_battling ?fled steps ~name ~by ~wild =
  if (steps.W.read_screen ()).overworld then ()
  else
    let battle = W.battle_steps steps ~name in
    let ride = by <> Sv_rules.Walk_args.On_foot in
    match
      Walk_wild_battle.check_interrupt battle ~wild ~ride ~expect_talk:true ()
    with
    | Ok Map_walk.Battle_over ->
        level_pitch steps;
        Option.iter (fun r -> r := true) fled
    | _ -> ()

(* The landmarks whose pictures hold, each at its bearing right of the
   camera. *)
let fresh_hits ?fled steps ~name ~by ~wild gate () =
  flee_if_battling ?fled steps ~name ~by ~wild;
  Sv_actions.Story_input.wait steps.W.submit
    (int_of_float Sv_rules.Keyframe_steer.reading_lag_ms);
  flee_if_battling ?fled steps ~name ~by ~wild;
  W.read_keyframe_hits steps gate ()

(* Refuse gate hits when a wild battle intro/menu hides the overworld minimap. *)
let overworld_gate_hits ?fled steps ~name ~by ~wild gate () =
  let hits = fresh_hits ?fled steps ~name ~by ~wild gate () in
  if (steps.W.read_screen ()).overworld then hits else None

let read_landmarks ?fled steps ~name ~by ~wild (g : R.t) () =
  match fresh_hits ?fled steps ~name ~by ~wild (landmark_gate g) () with
  | Some hits when List.length hits = List.length g.landmarks ->
      List.filter_map bearing (List.combine g.landmarks hits)
  | _ -> []

let fix_place steps ~name ~by ~wild (g : R.t) ~heading_prior ~prior ~radius =
  if g.landmarks = [] then None
  else
    let fled = ref false in
    let run_fix heading_prior =
      if Option.is_none heading_prior then level_pitch steps;
      Landmark_fix.look_round ?heading_prior
        {
          turn = turn_camera steps;
          read = read_landmarks ~fled steps ~name ~by ~wild g;
          log = W.log steps ~name;
        }
        ~prior ~radius
    in
    let first = run_fix heading_prior in
    if !fled && Option.is_some heading_prior then (
      fled := false;
      run_fix None)
    else first

let advance_pose (cur : Goal_walk.pose) ~hold_ms = function
  | Goal_walk.Ran_out (Some ((along, across), yaw_delta)) ->
      let h = cur.heading *. radians_per_degree in
      {
        Goal_walk.x = cur.x +. (along *. sin h) +. (across *. cos h);
        y = cur.y +. (along *. cos h) -. (across *. sin h);
        heading = R.wrap (cur.heading +. yaw_delta);
      }
  | Goal_walk.Ran_out None ->
      let h = cur.heading *. radians_per_degree in
      let s = float_of_int hold_ms /. ms_per_s in
      { cur with x = cur.x +. (s *. sin h); y = cur.y +. (s *. cos h) }
  | Goal_walk.Fled _ | Goal_walk.Stopped -> cur

let approach_walk_in steps ~name ~by ~until ~wild ~no_dialog (g : R.t)
    (pose : Goal_walk.pose ref) ~fled ~hold_ms =
  if !fled then (
    fled := false;
    Ok Goal_approach.Fled)
  else
    let cur = !pose in
    let hazards =
      Plane_hazards.in_frame g.hazards ~from:{ R.x = cur.x; y = cur.y }
        ~heading:cur.heading
    in
    Result.map
      (fun ended ->
        pose := advance_pose cur ~hold_ms ended;
        match ended with
        | Goal_walk.Fled _ -> Goal_approach.Fled
        | Goal_walk.Ran_out _ | Goal_walk.Stopped -> Goal_approach.Stepped)
      (run_straight steps ~name ~by ~until ~wild ~dodge_pokemon:true ~no_dialog
         { hold_ms; turn_deg = 0.; hazards; goal_side = 0.; stop_gate = None })

let run_approach steps ~name ~by ~until ~wild ~no_dialog (g : R.t)
    (a : R.approach) (p : Goal_walk.pose) =
  let pose = ref p in
  let fled = ref false in
  let turn ~deg =
    turn_camera steps ~deg;
    pose := { !pose with heading = R.wrap (!pose.heading +. deg) }
  in
  let s : Goal_approach.game_steps =
    {
      read_hits =
        (fun () ->
          fled := false;
          fresh_hits steps ~name ~by ~wild
            { G.references = a.look; frames = 1 }
            ());
      read_gate =
        overworld_gate_hits ~fled steps ~name ~by ~wild
          { a.gate with frames = 1 };
      turn;
      walk_in =
        approach_walk_in steps ~name ~by ~until ~wild ~no_dialog g pose ~fled;
      failed = W.failed ~name;
      log = W.log steps ~name;
    }
  in
  Goal_approach.run s a

let approach steps ~name ~by ~until ~wild ~no_dialog (g : R.t)
    (p : Goal_walk.pose) =
  match g.approach with
  | None -> Ok ()
  | Some a -> run_approach steps ~name ~by ~until ~wild ~no_dialog g a p

let make steps ~name ~by ~until ~wild ?(dodge_pokemon = true) ~no_dialog g :
    Goal_walk.game_steps =
  {
    turn_camera = turn_camera steps;
    run_straight =
      run_straight steps ~name ~by ~until ~wild ~dodge_pokemon ~no_dialog;
    fix_place = fix_place steps ~name ~by ~wild g;
    approach = approach steps ~name ~by ~until ~wild ~no_dialog g;
    failed = W.failed ~name;
    log = W.log steps ~name;
  }

let play steps ~name ~by ~until ~wild ?(dodge_pokemon = true) ~no_dialog =
  function
  | None -> Ok ()
  | Some g ->
      Result.map ignore
        (Goal_walk.run
           (make steps ~name ~by ~until ~wild ~dodge_pokemon ~no_dialog g)
           g)

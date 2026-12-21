module R = Sv_rules.Goal_route
module World = Meadow_world
module Run = Meadow_run
module Goal_walk = Sv_nav.Goal_walk

type landmark = { mark : R.landmark; truth : World.vec }

let half_view_deg =
  Meadow_geometry.degrees (atan (0.5 /. Sv_rules.Camera_focal.widths))

(* Each straight's heading off the plane's bearing, degrees: the plane's scale
   (1.15 from the door heading) fits 99.47's sticks from 1.12 to 1.18, 2
   degrees on its 60-degree legs. *)
let leg_spread_deg = 2.

(* A picture missed one look in ten; its bearing off by a degree or so. *)
let miss = 0.1
let bearing_sd = 1.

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

let in_view (w : World.t) l : Sv_nav.Landmark_fix.sighting option =
  let rel = bearing_to w l in
  if Float.abs rel <= half_view_deg && Random.State.float w.rng 1. >= miss then
    Some
      {
        landmark = l.mark;
        bearing_deg = rel +. (bearing_sd *. gauss w.rng);
        range_s = None;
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

(* The dodge's straight, a fled battle ending it at once; with [keyframe] the
   walk in to the spot, stopped once its gate holds. *)
let run_straight ?keyframe ~leg_spread_deg (run : Run.run) ~hold_ms =
  let w = run.world and d = Run.dodge_steps run in
  if Option.is_none keyframe then
    w.camera <- w.camera +. Meadow_noise.normal w.rng leg_spread_deg;
  Run.hold_probe run keyframe;
  let start = w.t_ms and ended = ref (Goal_walk.Ran_out None) in
  let check () =
    let at = w.t_ms in
    match d.check_interrupt () with
    | Ok Sv_walk.Map_walk.Battle_over ->
        ended := Goal_walk.Fled { ran_ms = at -. start };
        Ok Sv_walk.Map_walk.Battle_started
    | r -> r
  in
  Result.map
    (fun () -> !ended)
    (Sv_walk.Dodge_sticks.play
       { d with check_interrupt = check }
       ~gap:run.avoid ?keyframe
       ~camera_yaw:(World.camera_yaw w ~dead_ms:w.cam.press_dead_ms)
       [ forward hold_ms ])

(* The spot's pictures looked for, standing, once a reading is from after the
   last turn, as the console's approach reads them. *)
let fresh_hits (run : Run.run) gate () =
  Run.wait run Sv_rules.Keyframe_steer.reading_lag_ms;
  Run.read_fresh run gate

let walk_in run ~hold_ms =
  Result.map
    (function
      | Goal_walk.Fled _ -> Sv_nav.Goal_approach.Fled
      | Goal_walk.Ran_out _ | Goal_walk.Stopped -> Sv_nav.Goal_approach.Stepped)
    (run_straight ~leg_spread_deg:0. run ~hold_ms)

let approach_steps run (a : R.approach) : Sv_nav.Goal_approach.game_steps =
  let look = { Sv_rules.Keyframe_gate.references = a.look; frames = 1 } in
  {
    read_hits = fresh_hits run look;
    read_gate = fresh_hits run { a.gate with frames = 1 };
    turn = Run.turn run;
    walk_in = walk_in run;
    failed;
    log = ignore;
  }

let approach (run : Run.run) (goal : R.t) (_ : Goal_walk.pose) =
  match goal.approach with
  | Some a when run.pictures <> [] ->
      Sv_nav.Goal_approach.run (approach_steps run a) a
  | _ -> Ok ()

let steps (run : Run.run) ~leg_spread_deg ~landmarks goal : Goal_walk.game_steps
    =
  {
    turn_camera = Run.turn run;
    run_straight =
      (fun (s : Goal_walk.straight) ->
        run_straight ?keyframe:s.stop_gate ~leg_spread_deg run
          ~hold_ms:s.hold_ms);
    fix_place =
      (fun ~heading_prior ~prior ~radius ->
        Sv_nav.Landmark_fix.look_round ?heading_prior
          { turn = Run.turn run; read = read run.world landmarks; log = ignore }
          ~prior ~radius);
    approach = approach run goal;
    failed;
    log = ignore;
  }

let play world ~avoid ?pushed ?pictures ?(leg_spread_deg = leg_spread_deg)
    ~landmarks goal =
  let run = Run.start world ~avoid ~fled_camera:true ?pushed ?pictures () in
  let failure =
    match Goal_walk.run (steps run ~leg_spread_deg ~landmarks goal) goal with
    | Ok _ -> None
    | Error c -> Some (c.code ^ " " ^ c.detail)
  in
  Run.outcome run failure

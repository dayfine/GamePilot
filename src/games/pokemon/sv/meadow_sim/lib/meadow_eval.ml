module World = Meadow_world
module Run = Meadow_run

type settings = {
  pitch_deg : float;
  fall : float;
  lag_frames : int;
  turn_spread : float;
  noise : Meadow_noise.t;
  fled_camera : bool;
  reaim : bool;
  curious : bool;
  edges : bool;
  drift_deg : float;
}

let fitted =
  {
    pitch_deg = World.fitted.pitch_deg;
    fall = 0.;
    lag_frames = 3;
    turn_spread = 0.;
    noise = Meadow_noise.quiet;
    fled_camera = false;
    reaim = true;
    curious = true;
    edges = false;
    drift_deg = 0.;
  }

type summary = {
  scene : string;
  avoid : bool;
  seeds : int;
  pass : int;
  arrived : int;
  battle : int;
  fall : int;
  wedged : int;
  astray : int;
  turns_per_run : float;
  near_seen : float;
  false_per_run : float;
  battles_unseen : int * int;
  end_miss : float;
  clear_p5 : float;
  time_ratio : float;
  deg_per_run : float;
  switches_per_run : float;
  first_turn_range : float;
  far_turns_per_run : float;
}

let arrive_within = 1.5
let wedged_most_ms = 500.

(* How often the herd probe returns each thing per frame, from real frames
   with the real reader: a Girafarig within 3 s in 9 frames of 10, a friend or
   an item's beam in 1 of 100, a pale flyer never. *)
let herd_seen = 0.9
let stray_seen = 0.01

let herd_colour : World.kind -> float = function
  | Herd -> herd_seen
  | Companion | Item -> stray_seen
  | Pale -> 0.

let place_jitter = 0.3
let speed_jitter = 0.03
let camera_jitter = 2.

(* The last leg's heading: run c's Girafarig stood on lower ground along it. *)
let last_leg_deg = -48.
let jitter rng spread = Random.State.float rng (2. *. spread) -. spread

let tilt fall : World.vec =
  let leg = World.radians last_leg_deg in
  { x = -.fall *. sin leg; y = -.fall *. cos leg }

let jittered rng (t : World.thing) =
  match t.motion with
  | Follow _ -> ()
  | _ ->
      t.at <-
        {
          x = t.at.x +. jitter rng place_jitter;
          y = t.at.y +. jitter rng place_jitter;
        }

let world rng s (plane : Meadow_scene.plane) (scene : Meadow_scene.scene) =
  let cam =
    {
      World.fitted with
      pitch_deg = s.pitch_deg;
      turn_deg_per_ms =
        World.fitted.turn_deg_per_ms *. (1. +. jitter rng s.turn_spread);
    }
  in
  let things = scene.things () in
  List.iter (jittered rng) things;
  World.make ~cam ~tilt:(tilt s.fall)
    ~speed:(1. +. jitter rng speed_jitter)
    ~camera:(jitter rng camera_jitter) ~herd_colour ~rng ~hazards:plane.hazards
    things

let median l =
  match List.sort compare l with
  | [] -> Float.nan
  | s -> List.nth s (List.length s / 2)

let point_json (p : World.vec) : Yojson.Basic.t =
  `List [ `Float p.x; `Float p.y ]

let battle_json (b : Run.battle) : Yojson.Basic.t =
  `String (b.leg ^ " " ^ b.with_)

let trace_json (o : Run.outcome) : Yojson.Basic.t =
  `Assoc
    [
      ("trace", `List (List.map point_json o.trace));
      ("battles", `List (List.map battle_json o.battles));
      ("fell", Option.fold ~none:`Null ~some:(fun s -> `String s) o.fell);
      ("failure", Option.fold ~none:`Null ~some:(fun s -> `String s) o.failure);
      ("turns", `Int o.turns);
    ]

let traced_runs = 3

let keep_trace ~trace_dir ~avoid (scene : Meadow_scene.scene) seed o =
  match trace_dir with
  | Some dir when seed < traced_runs ->
      Yojson.Basic.to_file
        (Printf.sprintf "%s/%s.%s.%d.json" dir scene.name
           (if avoid then "avoid" else "plain")
           seed)
        (trace_json o)
  | _ -> ()

let rng_salt = 20261215
let run_seed ~seed = Random.State.make [| seed; rng_salt |]

(* Every leg's sticks turned by the drift: a recording held a little off, as
   the walk that ran left off the meadow's rim (run 99.55 testing-2). *)
let drifted deg (l : Run.leg) =
  let turn (m : Sv_rules.Walk_args.stick_move) =
    let x, y = Sv_walk.Pokemon_dodge.turned deg (m.x, m.y) in
    { m with x; y }
  in
  if deg = 0. then l else { l with moves = List.map turn l.moves }

let play w legs s ~avoid =
  Run.play w ~avoid ~lag_frames:s.lag_frames ~noise:s.noise
    ~fled_camera:s.fled_camera ~reaim:s.reaim ~curious:s.curious ~edges:s.edges
    (List.map (drifted s.drift_deg) legs)

let outcomes plane legs ~seeds ?trace_dir s ~avoid scene =
  List.init seeds (fun seed ->
      let o = play (world (run_seed ~seed) s plane scene) legs s ~avoid in
      keep_trace ~trace_dir ~avoid scene seed o;
      o)

let count p l = List.length (List.filter p l)

let percentile share l =
  match List.sort compare l with
  | [] -> Float.nan
  | s ->
      let n = List.length s in
      List.nth s (min (n - 1) (int_of_float (share *. float_of_int n)))

let low_share = 0.05

(* A run's legs' recorded time: what it takes with no detour. *)
let moving (l : Run.leg) =
  List.exists
    (fun (m : Sv_rules.Walk_args.stick_move) ->
      Float.hypot m.x m.y >= World.still)
    l.moves

let recorded_ms legs =
  List.fold_left
    (fun a (l : Run.leg) ->
      List.fold_left
        (fun a (m : Sv_rules.Walk_args.stick_move) ->
          a +. float_of_int m.hold_ms)
        a l.moves)
    0. (List.filter moving legs)

let steering_of ~legs ~seeds (os : Run.outcome list) s =
  let st (o : Run.outcome) = o.steering in
  let per f =
    List.fold_left (fun a o -> a +. f o) 0. os /. float_of_int seeds
  in
  {
    s with
    clear_p5 = percentile low_share (List.map (fun o -> (st o).min_clear) os);
    time_ratio =
      median
        (List.map (fun (o : Run.outcome) -> o.ran_ms /. recorded_ms legs) os);
    deg_per_run = per (fun o -> (st o).deg_turned);
    switches_per_run = per (fun o -> float_of_int (st o).side_switches);
    first_turn_range =
      median (List.filter_map (fun o -> (st o).first_turn_range) os);
    far_turns_per_run = per (fun o -> float_of_int (st o).far_turns);
  }

let sum f l = List.fold_left (fun a x -> a + f x) 0 l
let per_run seeds n = float_of_int n /. float_of_int seeds

let share a b =
  if b = 0 then Float.nan else 100. *. float_of_int a /. float_of_int b

let summarize ~target ~seeds ~avoid scene (os : Run.outcome list) =
  let miss (o : Run.outcome) = World.distance o.ended target in
  let battle (o : Run.outcome) = o.battles <> []
  and fell (o : Run.outcome) = Option.is_some o.fell
  and wedged (o : Run.outcome) = o.wedged_ms > wedged_most_ms
  and astray o = miss o > arrive_within in
  let failed o = battle o || fell o || wedged o || astray o in
  let battles = List.concat_map (fun (o : Run.outcome) -> o.battles) os in
  {
    scene;
    avoid;
    seeds;
    pass = count (fun o -> not (failed o)) os;
    arrived = count (fun o -> not (fell o || wedged o || astray o)) os;
    battle = count battle os;
    fall = count fell os;
    wedged = count wedged os;
    astray = count astray os;
    turns_per_run = per_run seeds (sum (fun (o : Run.outcome) -> o.turns) os);
    near_seen =
      share
        (sum (fun (o : Run.outcome) -> o.frames_wild_near_seen) os)
        (sum (fun (o : Run.outcome) -> o.frames_wild_near) os);
    false_per_run =
      per_run seeds (sum (fun (o : Run.outcome) -> o.false_sightings) os);
    battles_unseen =
      ( count (fun (b : Run.battle) -> b.seen_before = 0) battles,
        List.length battles );
    end_miss = median (List.map miss os);
    clear_p5 = Float.nan;
    time_ratio = Float.nan;
    deg_per_run = 0.;
    switches_per_run = 0.;
    first_turn_range = Float.nan;
    far_turns_per_run = 0.;
  }

let run plane legs ~target ~seeds ?trace_dir s ~avoid
    (scene : Meadow_scene.scene) =
  let os = outcomes plane legs ~seeds ?trace_dir s ~avoid scene in
  steering_of ~legs ~seeds os (summarize ~target ~seeds ~avoid scene.name os)

let line s =
  let unseen, all = s.battles_unseen in
  Printf.sprintf
    "%-8s %-6s pass %3d/%d arrived %3d | battle %3d fall %3d wedged %3d astray \
     %3d | end miss med %.1f s | turns/run %4.1f | near wild seen %3.0f%% | \
     false sightings/run %5.1f | battles unseen %d/%d | clear p5 %.2f | time \
     x%.2f | deg/run %4.0f switches/run %.1f | first turn at %.1f s | far \
     turns/run %.1f"
    s.scene
    (if s.avoid then "avoid" else "plain")
    s.pass s.seeds s.arrived s.battle s.fall s.wedged s.astray s.end_miss
    s.turns_per_run s.near_seen s.false_per_run unseen all s.clear_p5
    s.time_ratio s.deg_per_run s.switches_per_run s.first_turn_range
    s.far_turns_per_run

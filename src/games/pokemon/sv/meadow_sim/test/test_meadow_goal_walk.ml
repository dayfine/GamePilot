(* The goal walk (Sv_walk.Goal_walk) against the replayed recording, in a
   meadow where a battle the readers never saw coming strikes 4 to 22 s in,
   leaves the camera at a random heading and pushes the player 1 to 3 s some
   way: the user, "we know its location, right? we still first try to reach
   that location by coordinate / position?". The goal walk heads for the rock
   spot on the plane through the plane's route points and fixes its place from
   the landmarks' bearings after the flee; it must arrive (within 1.5 s, no
   fall) 45 times of 50. Plan 99.56's replayed sticks, dodging as on the
   console, must miss more often than not. *)
open OUnit2
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene
module Goal = Sv_meadow_sim.Meadow_goal
module R = Sv_rules.Goal_route

let plane_json =
  Yojson.Basic.from_file
    "../../programs/autostory/planes/area-zero-station-1-to-2.plane.json"

let plane = Scene.plane_of_json plane_json

let point id =
  match List.assoc_opt id plane.waypoints with
  | Some (v : World.vec) -> { R.x = v.x; y = v.y }
  | None -> { R.x = Float.nan; y = Float.nan }

let marks =
  let open Yojson.Basic.Util in
  List.map
    (fun j ->
      ( j |> member "id" |> to_string,
        { R.x = j |> member "x" |> to_number; y = j |> member "y" |> to_number },
        j |> member "error" |> to_number ))
    (plane_json |> member "landmarks" |> to_list)

let landmark_ids =
  [
    "big-tree";
    "rim-boulder";
    "ledge-tree";
    "boulder-pile";
    "stone-arch";
    "tall-waterfall";
  ]

let reference : Sv_rules.Keyframe_gate.reference =
  { image = "sim.png"; min_inliers = 0; scale = None; yaw_deg = None }

let landmarks =
  List.filter_map
    (fun id ->
      Option.map
        (fun (_, at, error) -> { R.id; at; error; reference; at_deg = 0. })
        (List.find_opt (fun (i, _, _) -> i = id) marks))
    landmark_ids

(* Plan 99.57's approach: the spot's pictures looked for, the walk in stopped
   by its key-frame gate (Meadow_keyframe). *)
let approach =
  let open Yojson.Basic.Util in
  let plan =
    Yojson.Basic.from_file
      "../../programs/autostory/plans/99.57-area-zero-rock-spot-goal-walk.plan.json"
  in
  let event =
    List.find
      (fun e -> e |> member "id" |> to_string = "to_rock_spot")
      (plan |> member "checkpoint" |> member "events" |> to_list)
  in
  match
    ( Sv_plan_format.action_of_plan ~game:"sv" "walk",
      Yojson.Safe.from_string (Yojson.Basic.to_string (member "args" event)) )
  with
  | Some read, `Assoc args -> (
      match read ~where:"to_rock_spot." args with
      | Ok (Sv_rules.Action.Move (Walk { goal = Some g; _ })) -> g.approach
      | Ok _ -> failwith "not a goal walk"
      | Error e -> failwith e)
  | _ -> failwith "no walk decoder"

let goal =
  {
    R.from = { x = 0.; y = 0. };
    from_heading = 0.;
    via = List.map point [ "terrace-lawn"; "slab-low-end"; "past-slab" ];
    goal = point "rock-item-spot";
    within = 1.;
    landmarks;
    approach;
  }

let replay =
  List.find
    (fun (l : Run.leg) -> l.name = "to_rock_spot")
    (Scene.legs_of_json
       (Yojson.Basic.from_file
          "../../programs/autostory/plans/99.56-area-zero-rock-spot-keyframe-steer.plan.json"))

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

(* The console's running turn rate, so the recording plays as it did. *)
let console_cam = { World.fitted with turn_deg_per_ms = 0.079 }

(* Each seed's meadow: the landmarks a little off the plane's places, the
   player's speed 3% either way, and with [ambush] a battle 4 to 22 s in. *)
let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let world ~ambush seed =
  let rng = Random.State.make [| seed; 9957 |] in
  let things =
    if ambush then
      [
        World.thing "ambusher" Herd { x = 1000.; y = 1000. } ~unseen_beyond:0.
          ~motion:(Ambush { at_ms = 4000. +. Random.State.float rng 18000. });
      ]
    else []
  in
  let truth (l : R.landmark) =
    {
      Goal.mark = l;
      truth =
        {
          x = l.at.x +. jitter rng (l.error /. 2.);
          y = l.at.y +. jitter rng (l.error /. 2.);
        };
    }
  in
  ( World.make ~cam:console_cam
      ~speed:(1. +. jitter rng 0.03)
      ~herd_colour ~rng ~hazards:plane.hazards things,
    List.map truth landmarks )

let seeds = 50
let near = 1.5
let goal_vec = { World.x = goal.goal.x; y = goal.goal.y }

let arrived (o : Run.outcome) =
  Option.is_none o.fell && World.distance o.ended goal_vec <= near

let count f = List.length (List.filter Fun.id (List.init seeds f))

(* The spot's pictures stand on the rock spot, the camera as 99.56's recording
   arrives there. *)
let pictures =
  Sv_meadow_sim.Meadow_pictures.at_spot ~spot:goal_vec
    ~heading:
      (Sv_walk.Recorded_path.camera_turn replay.moves ~from_ms:0.
         ~to_ms:(float_of_int (Sv_walk.Timed_sticks.total_ms replay.moves)))

let goal_arrives ~ambush seed =
  let w, landmarks = world ~ambush seed in
  let o = Goal.play w ~avoid:true ~pushed:ambush ~pictures ~landmarks goal in
  if Sys.getenv_opt "GOAL_DEBUG" <> None && not (arrived o) then
    Printf.printf "seed %d: ended (%.1f, %.1f) fell %s battles %d failure %s\n"
      seed o.ended.x o.ended.y
      (Option.value o.fell ~default:"-")
      (List.length o.battles)
      (Option.value o.failure ~default:"-");
  arrived o

let replay_arrives ~ambush seed =
  let w, _ = world ~ambush seed in
  arrived
    (Run.play w ~avoid:true ~fled_camera:true ~pushed:ambush ~reaim:false
       [ replay ])

let goal_bar = 45

let test_goal_vs_replay _ =
  let g0 = count (goal_arrives ~ambush:false)
  and r0 = count (replay_arrives ~ambush:false)
  and g = count (goal_arrives ~ambush:true)
  and r = count (replay_arrives ~ambush:true) in
  Printf.printf
    "rock spot within %.1f s of %d: no battle goal %d replay %d | battle push \
     goal %d replay %d\n"
    near seeds g0 r0 g r;
  assert_bool (Printf.sprintf "goal walk arrived %d/%d" g seeds) (g >= goal_bar);
  assert_bool
    (Printf.sprintf "replay arrived %d/%d, should miss most" r seeds)
    (2 * r < seeds)

(* The landmark fix alone: a player pushed anywhere within 4 s of a believed
   place, the camera at a random heading, placed again from the bearings. *)
let fix_error seed =
  let w, landmarks = world ~ambush:false seed in
  let rng = Random.State.make [| seed; 4 |] in
  let believed = { R.x = -14. +. jitter rng 6.; y = 18. +. jitter rng 6. } in
  w.player <-
    { x = believed.x +. jitter rng 3.; y = believed.y +. jitter rng 3. };
  w.camera <- Random.State.float rng 360.;
  let run = Run.start w ~avoid:false () in
  match
    Sv_walk.Landmark_fix.look_round
      {
        turn = Run.turn run;
        read = Sv_meadow_sim.Meadow_goal.read_for_test w landmarks;
        log = ignore;
      }
      ~prior:believed ~radius:5.
  with
  | Some f -> Float.hypot (f.x -. w.player.x) (f.y -. w.player.y)
  | None -> Float.infinity

let test_fix_error _ =
  let errs = List.sort compare (List.init seeds fix_error) in
  let median = List.nth errs (seeds / 2)
  and p90 = List.nth errs (seeds * 9 / 10) in
  Printf.printf "landmark fix error over %d pushes: median %.2f s, p90 %.2f s\n"
    seeds median p90;
  assert_bool (Printf.sprintf "median fix error %.2f s" median) (median <= 1.)

let () =
  run_test_tt_main
    ("sv meadow goal walk"
    >::: [
           "goal walk arrives, replay misses" >:: test_goal_vs_replay;
           "landmark fix error" >:: test_fix_error;
         ])

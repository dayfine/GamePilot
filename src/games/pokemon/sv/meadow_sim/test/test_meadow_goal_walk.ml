(* The goal walk (Sv_walk.Goal_walk) in a meadow laid out as the scaled plane
   (area-zero-station-1-to-2-scaled: bearings from the door heading x1.15, from
   right-stick full circles), the camera turning as measured (0.088 deg/ms, a
   short tap's loss, 2% a press), each straight 2 degrees off at random, the
   key frames read 0.8 s late and the plane's rocks and walls in the way.

   Fidelity first: before any arrival rate counts, the simulator must give
   what the console gave. 99.47's sticks pass the rock spot; 99.57 run 1 (the
   old plane's three route points) presses into rock; 99.57 run 4 (its five)
   ends right of the spot. Then the bar: plan 99.58 (99.57 on the scaled plane)
   arrives within 1.5 s 45 times of 50, without battles and with a battle the
   readers never saw coming 4 to 22 s in that leaves the camera at a random
   heading and pushes the player 1 to 3 s. *)
open OUnit2
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene
module Goal = Sv_meadow_sim.Meadow_goal
module R = Sv_rules.Goal_route

let plane_json =
  Yojson.Basic.from_file
    "../../programs/autostory/planes/area-zero-station-1-to-2-scaled.plane.json"

let plane = Scene.plane_of_json plane_json

let waypoint id =
  match List.assoc_opt id plane.waypoints with
  | Some v -> v
  | None -> { World.x = Float.nan; y = Float.nan }

let spot = waypoint "rock-item-spot"
let gap = waypoint "big-tree-gap"

(* Where each landmark truly stands, and how far off the plane may have it. *)
let marks =
  let open Yojson.Basic.Util in
  List.map
    (fun j ->
      ( j |> member "id" |> to_string,
        ( {
            World.x = j |> member "x" |> to_number;
            y = j |> member "y" |> to_number;
          },
          j |> member "error" |> to_number ) ))
    (plane_json |> member "landmarks" |> to_list)

let plan name =
  Yojson.Basic.from_file
    ("../../programs/autostory/plans/" ^ name ^ ".plan.json")

let event plan id =
  let open Yojson.Basic.Util in
  List.find
    (fun e -> e |> member "id" |> to_string = id)
    (plan |> member "checkpoint" |> member "events" |> to_list)

(* A plan's goal walk as the walk decodes it. *)
let goal_of name =
  let open Yojson.Basic.Util in
  let e = event (plan name) "to_rock_spot" in
  match
    ( Sv_plan_format.action_of_plan ~game:"sv" "walk",
      Yojson.Safe.from_string (Yojson.Basic.to_string (member "args" e)) )
  with
  | Some read, `Assoc args -> (
      match read ~where:"to_rock_spot." args with
      | Ok (Sv_rules.Action.Move (Walk { goal = Some g; _ })) -> g
      | Ok _ -> failwith "not a goal walk"
      | Error e -> failwith e)
  | _ -> failwith "no walk decoder"

let g99_57 = goal_of "99.57-area-zero-rock-spot-goal-walk"
let g99_58 = goal_of "99.58-area-zero-rock-spot-scaled-goal-walk"

(* 99.57 as run 1 ran it, before 15be764a7 added the rim boulder and the big
   tree's gap: through terrace-lawn, slab-low-end and past-slab only. *)
let g99_57_run1 =
  { g99_57 with via = List.filteri (fun i _ -> i < 3) g99_57.via }

let replay_leg name id =
  List.find (fun (l : Run.leg) -> l.name = id) (Scene.legs_of_json (plan name))

let replay =
  replay_leg "99.56-area-zero-rock-spot-keyframe-steer" "to_rock_spot"

let sticks_99_47 =
  replay_leg "99.47-area-zero-rock-spot-aligned-b" "to_rock_spot"

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

(* Each seed's meadow: the landmarks a little off the plane's places, the
   player's speed 3% either way, and with [ambush] a battle 4 to 22 s in. *)
let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let truth rng (l : R.landmark) =
  let at, error =
    match List.assoc_opt l.id marks with
    | Some m -> m
    | None -> ({ World.x = l.at.x; y = l.at.y }, l.error)
  in
  {
    Goal.mark = l;
    truth =
      {
        x = at.x +. jitter rng (error /. 2.);
        y = at.y +. jitter rng (error /. 2.);
      };
  }

let world ?(ambush = false) (g : R.t) seed =
  let rng = Random.State.make [| seed; 9957 |] in
  let things =
    if ambush then
      [
        World.thing "ambusher" Herd { x = 1000.; y = 1000. } ~unseen_beyond:0.
          ~motion:(Ambush { at_ms = 4000. +. Random.State.float rng 18000. });
      ]
    else []
  in
  ( World.make ~cam:World.measured
      ~speed:(1. +. jitter rng 0.03)
      ~herd_colour ~rng ~hazards:plane.hazards things,
    List.map (truth rng) g.landmarks )

let seeds = 50
let near = 1.5

let arrived (o : Run.outcome) =
  Option.is_none o.fell && World.distance o.ended spot <= near

let count f = List.length (List.filter Fun.id (List.init seeds f))
let debug = Sys.getenv_opt "GOAL_DEBUG" <> None

(* The spot's pictures stand on the rock spot, the camera as 99.56's recording
   arrives there. *)
let pictures =
  Sv_meadow_sim.Meadow_pictures.at_spot ~spot
    ~heading:
      (Sv_walk.Recorded_path.camera_turn replay.moves ~from_ms:0.
         ~to_ms:(float_of_int (Sv_walk.Timed_sticks.total_ms replay.moves)))

let goal_play ?(label = "") ?(ambush = false) ?(pictures = pictures) g seed =
  let w, landmarks = world ~ambush g seed in
  let o = Goal.play w ~avoid:true ~pushed:ambush ~pictures ~landmarks g in
  if debug then
    Printf.printf
      "  %s seed %d: ended (%.1f, %.1f) %.1f s off, wedged %.1f s, fell %s, \
       battles %d, failure %s\n"
      label seed o.ended.x o.ended.y
      (World.distance o.ended spot)
      (o.wedged_ms /. 1000.)
      (Option.value o.fell ~default:"-")
      (List.length o.battles)
      (Option.value o.failure ~default:"-");
  o

(* How far right of the line from the big tree's gap to the spot a place is,
   seconds. *)
let right_of_gap_line (p : World.vec) =
  let h = R.bearing { x = gap.x; y = gap.y } { x = spot.x; y = spot.y } in
  let a = h *. Float.pi /. 180. in
  ((p.x -. spot.x) *. cos a) -. ((p.y -. spot.y) *. sin a)

(* Fidelity: each console result, as a share of seeds that must show it. *)
let most = seeds / 2

let closest (o : Run.outcome) =
  List.fold_left
    (fun m p -> Float.min m (World.distance p spot))
    Float.infinity o.trace

(* 99.47 testing-2 and testing-4 reached the rock spot on the user's sticks,
   avoidance off. *)
let sticks_pass seed =
  let w, _ = world g99_57 seed in
  let o = Run.play w ~avoid:false [ sticks_99_47 ] in
  if debug then
    Printf.printf "  99.47 seed %d: closest %.1f s, ended (%.1f, %.1f)\n" seed
      (closest o) o.ended.x o.ended.y;
  Option.is_none o.fell && closest o <= near

(* 99.57 run 1 pressed into the rock face left of the big tree. *)
let run1_wedged seed =
  let o = goal_play ~label:"run1" ~pictures:[] g99_57_run1 seed in
  o.wedged_ms >= 1000. && not (arrived o)

(* 99.57 run 4 ended about 5 s right of the spot. *)
let run4_right seed =
  let o = goal_play ~label:"run4" ~pictures:[] g99_57 seed in
  right_of_gap_line o.ended >= near

let test_fidelity _ =
  let rows =
    [
      ("99.47 sticks pass the spot", count sticks_pass);
      ("99.57-1 wedged on rock", count run1_wedged);
      ("99.57-4 ends right of the spot", count run4_right);
    ]
  in
  List.iter
    (fun (name, n) -> Printf.printf "fidelity: %s %d/%d\n" name n seeds)
    rows;
  List.iter
    (fun (name, n) ->
      assert_bool (Printf.sprintf "%s: %d/%d" name n seeds) (n > most))
    rows

let goal_arrives ~ambush g seed = arrived (goal_play ~ambush g seed)

let replay_arrives ~ambush seed =
  let w, _ = world ~ambush g99_58 seed in
  arrived
    (Run.play w ~avoid:true ~fled_camera:true ~pushed:ambush ~reaim:false
       [ replay ])

let goal_bar = 45

let test_goal_vs_replay _ =
  let old0 = count (goal_arrives ~ambush:false g99_57)
  and old = count (goal_arrives ~ambush:true g99_57)
  and g0 = count (goal_arrives ~ambush:false g99_58)
  and g = count (goal_arrives ~ambush:true g99_58)
  and r = count (replay_arrives ~ambush:true) in
  Printf.printf
    "rock spot within %.1f s of %d: no battle 99.57 %d 99.58 %d | battle push \
     99.57 %d 99.58 %d replay %d\n"
    near seeds old0 g0 old g r;
  assert_bool
    (Printf.sprintf "99.58 without battles arrived %d/%d" g0 seeds)
    (g0 >= goal_bar);
  assert_bool
    (Printf.sprintf "99.58 with a battle push arrived %d/%d" g seeds)
    (g >= goal_bar);
  assert_bool
    (Printf.sprintf "replay arrived %d/%d, should miss most" r seeds)
    (2 * r < seeds)

(* The landmark fix alone: a player pushed anywhere within 4 s of a believed
   place, the camera at a random heading, placed again from the bearings. *)
let fix_error seed =
  let w, landmarks = world g99_58 seed in
  let rng = Random.State.make [| seed; 4 |] in
  let believed = { R.x = -15. +. jitter rng 6.; y = 15. +. jitter rng 6. } in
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
           "fidelity: console results reproduced" >:: test_fidelity;
           "goal walk arrives, replay misses" >:: test_goal_vs_replay;
           "landmark fix error" >:: test_fix_error;
         ])

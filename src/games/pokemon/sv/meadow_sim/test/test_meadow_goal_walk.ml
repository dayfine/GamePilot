(* The goal walk (Sv_walk.Goal_walk) in a meadow laid out as the scaled plane
   (area-zero-station-1-to-2-scaled: bearings from the door heading x1.15, from
   right-stick full circles), the camera turning as measured (0.088 deg/ms, a
   short tap's loss, 2% a press), each straight 2 degrees off at random, the
   key frames read 0.8 s late and the plane's rocks and walls in the way.
   Pictures match as the console's frames show (area-zero-perception.json):
   a landmark only within its measured range and view, at its hit rate, with
   its false matches; each spot picture out to its measured range.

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
module G = Sv_meadow_sim.Meadow_geometry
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

(* Each picture's sight as the console's frames show it (dev/sv/perception.py
   table --write): how far and how far off centre it matches, how often, and
   its false matches. *)
let perception = Yojson.Basic.from_file "area-zero-perception.json"

let measured_entry image =
  let open Yojson.Basic.Util in
  match perception |> member "pictures" |> member image with
  | `Null -> failwith ("no measured sight for " ^ image)
  | j -> j

let measured_sight (l : R.landmark) : Goal.sight =
  let open Yojson.Basic.Util in
  let j = measured_entry l.reference.image in
  {
    min_range =
      (match j |> member "min_range_s" with `Null -> 0. | v -> to_number v);
    max_range = j |> member "max_range_s" |> to_number;
    half_view_deg = j |> member "half_view_deg" |> to_number;
    hit_rate = j |> member "hit_rate" |> to_number;
    false_rate = j |> member "false_rate" |> to_number;
    false_deg = j |> member "false_deg" |> to_number_option;
    range_rel_sd =
      (match j |> member "range_rel_sd" with `Null -> 0.12 | v -> to_number v);
  }

let generous_sight (_ : R.landmark) = Goal.any_range

let truth ?(sight = measured_sight) rng (l : R.landmark) =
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
    sight = sight l;
  }

let world ?(ambush = false) ?(extra = []) ?sight (g : R.t) seed =
  let rng = Random.State.make [| seed; 9957 |] in
  let things =
    extra
    @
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
    List.map (truth ?sight rng) g.landmarks )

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

(* With GOAL_TRACE=<file>, each goal walk's outcome and path (every 200 ms) as
   a JSON line, for dev/sv/goal_walk_diag.py to sort and draw. *)
let trace_file = Sys.getenv_opt "GOAL_TRACE"
let trace_every = 4

let trace_json ~label ~ambush seed (o : Run.outcome) =
  let pt (p : World.vec) = `List [ `Float p.x; `Float p.y ] in
  `Assoc
    [
      ("label", `String label);
      ("seed", `Int seed);
      ("ambush", `Bool ambush);
      ("ended", pt o.ended);
      ("wedged_ms", `Float o.wedged_ms);
      ("fell", Option.fold ~none:`Null ~some:(fun s -> `String s) o.fell);
      ("failure", Option.fold ~none:`Null ~some:(fun s -> `String s) o.failure);
      ( "battles",
        `List (List.map (fun (b : Run.battle) -> `Float b.at_ms) o.battles) );
      ( "trace",
        `List
          (List.map pt
             (List.filteri (fun i _ -> i mod trace_every = 0) o.trace)) );
    ]

let write_trace ~label ~ambush seed o =
  Option.iter
    (fun file ->
      let oc = open_out_gen [ Open_append; Open_creat; Open_text ] 0o644 file in
      output_string oc
        (Yojson.Basic.to_string (trace_json ~label ~ambush seed o) ^ "\n");
      close_out oc)
    trace_file

(* With GOAL_LOG, the walk's log lines, the true place and camera in brackets. *)
let log =
  if Sys.getenv_opt "GOAL_LOG" = None then ignore
  else fun ((w : World.t), line) ->
    Printf.printf "    [%.1f (%.2f,%.2f) cam %.0f] %s\n" (w.t_ms /. 1000.)
      w.player.x w.player.y w.camera line

(* The spot's pictures as measured: each fits out to the range where the
   console's frames last held it at the plan's least inliers, none for a
   picture that never held. *)
let measured_pictures (g : R.t) =
  let open Yojson.Basic.Util in
  let least image =
    match g.approach with
    | Some a -> (
        match
          List.find_opt
            (fun (r : Sv_rules.Keyframe_gate.reference) -> r.image = image)
            a.look
        with
        | Some r -> float_of_int r.min_inliers
        | None -> 0.)
    | None -> 0.
  in
  List.map
    (fun (p : Sv_meadow_sim.Meadow_keyframe.picture) ->
      let reach = measured_entry p.image |> member "max_range_s" |> to_number in
      {
        p with
        range =
          reach
          /. (1.
             -. (least p.image /. Sv_meadow_sim.Meadow_keyframe.peak_inliers));
      })
    pictures

let goal_play ?(label = "") ?(ambush = false) ?extra ?sight
    ?(pictures = measured_pictures g99_58) g seed =
  let w, landmarks = world ~ambush ?extra ?sight g seed in
  let o = Goal.play w ~avoid:true ~pushed:ambush ~pictures ~log ~landmarks g in
  write_trace ~label ~ambush seed o;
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

(* 99.57 run 1's last straight (past-slab to the spot, 18.5 s) met a Pokémon
   that noticed the walk 12.2 s in: the walk ran from it at 60 to 90 degrees
   right, stood 2.3 s right of its line, and came back over the last 5 s
   (story.log). The same Pokémon, as test_meadow_charger_return places run 3's:
   1.5 s ahead and 1.3 s left of where the walk is then, facing it. Run 1's
   first three straights are 18.4 s of running. *)
let run1_noticed_s = 18.4 +. 12.2

let along_trace (trace : World.vec list) s =
  let rec go ran = function
    | a :: (b :: _ as rest) ->
        let ran = ran +. World.distance a b in
        if ran >= s then Some (a, b) else go ran rest
    | _ -> None
  in
  go 0. trace

let run1_charger seed =
  let quiet = goal_play ~pictures:[] g99_57_run1 seed in
  match along_trace quiet.trace run1_noticed_s with
  | None -> []
  | Some (a, b) ->
      let h = G.heading_of (G.sub b a) in
      let at =
        G.(add a (add (scale 1.5 (dir h)) (scale 1.3 (dir (h -. 90.)))))
      in
      [
        World.thing "run-1-charger" Herd at
          ~facing:(G.heading_of (G.sub a at))
          ~notice:
            {
              range = 2.0;
              half_cone = 35.;
              around = 1.0;
              charge_speed = 1.0;
              charge_ms = 1500.;
            };
      ]

(* 99.57 run 1 pressed into the rock face left of the big tree for 6 s or
   more. *)
let run1_wedge seed =
  let o =
    goal_play ~label:"run1" ~extra:(run1_charger seed) ~pictures:[] g99_57_run1
      seed
  in
  if arrived o then 0. else o.wedged_ms

(* The console's wedge: 6 s or more. *)
let console_wedge_ms = 6000.

(* 99.57 run 4 ended about 5 s right of the spot. *)
let run4_right seed =
  let o = goal_play ~label:"run4" ~pictures:[] g99_57 seed in
  right_of_gap_line o.ended >= near

let test_fidelity _ =
  let wedges = List.init seeds run1_wedge in
  let wedged least = List.length (List.filter (fun w -> w >= least) wedges) in
  Printf.printf
    "fidelity: 99.57-1 with its flee detour wedged >= %.0f s %d/%d (median \
     %.1f s)\n"
    (console_wedge_ms /. 1000.)
    (wedged console_wedge_ms) seeds
    (List.nth (List.sort compare wedges) (seeds / 2) /. 1000.);
  let rows =
    [
      ("99.47 sticks pass the spot", count sticks_pass);
      ("99.57-1 wedged on rock", wedged 1000.);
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

let goal_arrives ?label ?sight ?pictures ~ambush g seed =
  arrived (goal_play ?label ?sight ?pictures ~ambush g seed)

let replay_arrives ~ambush seed =
  let w, _ = world ~ambush g99_58 seed in
  arrived
    (Run.play w ~avoid:true ~fled_camera:true ~pushed:ambush ~reaim:false
       [ replay ])

let goal_bar = 45

let test_goal_vs_replay _ =
  let old0 = count (goal_arrives ~label:"99.57" ~ambush:false g99_57)
  and old = count (goal_arrives ~label:"99.57" ~ambush:true g99_57)
  and g0 = count (goal_arrives ~label:"99.58" ~ambush:false g99_58)
  and g = count (goal_arrives ~label:"99.58" ~ambush:true g99_58)
  and r = count (replay_arrives ~ambush:true) in
  let generous ambush =
    count (goal_arrives ~sight:generous_sight ~pictures ~ambush g99_58)
  in
  Printf.printf
    "99.58 as the simulator saw before (landmarks at any range, the spot's \
     pictures 4-12 s): no battle %d battle push %d\n"
    (generous false) (generous true);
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
let fix_error ?sight g seed =
  let w, landmarks = world ?sight g seed in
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

let fix_errors ?sight g =
  let errs = List.sort compare (List.init seeds (fix_error ?sight g)) in
  (List.nth errs (seeds / 2), List.nth errs (seeds * 9 / 10))

(* Realism: plan 99.58 among the wild Pokémon the console's runs saw along the
   route (dev/sv/herd_sightings.py: about 14 a run, most left of the legs that
   turn left), each where one run saw it, 0.4 s either way, facing anywhere,
   noticing and charging as the scenes file's Girafarig (2 s in a 35-degree
   cone or 1 s around, 1.5 s at the player's speed); and the three friends
   walking with us, standing ahead at the door and trailing the player by about
   a second (Meadow_world.Trail), in its way. Seed i takes run i mod 5's
   Pokémon. *)
let herd_json = Yojson.Basic.from_file "../scenes/area-zero-goal-walk-herd.json"

let herd_runs =
  let open Yojson.Basic.Util in
  List.map
    (fun (_, l) ->
      List.map
        (fun j ->
          ( j |> member "leg" |> to_int,
            j |> member "along" |> to_number,
            j |> member "side" |> to_number ))
        (to_list l))
    (herd_json |> member "runs" |> to_assoc)

let route_points (g : R.t) = Array.of_list ((g.from :: g.via) @ [ g.goal ])
let herd_jitter = 0.4

let herd_notice : World.notice =
  {
    range = 2.0;
    half_cone = 35.;
    around = 1.0;
    charge_speed = 1.0;
    charge_ms = 1500.;
  }

let on_leg (g : R.t) (leg, along, side) : World.vec =
  let pts = route_points g in
  let a = pts.(leg) and b = pts.(leg + 1) in
  let d = R.distance a b in
  let ux = (b.x -. a.x) /. d and uy = (b.y -. a.y) /. d in
  {
    x = a.x +. (along *. ux) +. (side *. uy);
    y = a.y +. (along *. uy) -. (side *. ux);
  }

let herd (g : R.t) seed =
  let rng = Random.State.make [| seed; 58 |] in
  let run = List.nth herd_runs (seed mod List.length herd_runs) in
  List.mapi
    (fun i p ->
      let at = on_leg g p in
      World.thing
        (Printf.sprintf "herd-%d" i)
        Herd
        {
          x = at.x +. jitter rng herd_jitter;
          y = at.y +. jitter rng herd_jitter;
        }
        ~facing:(Random.State.float rng 360.)
        ~notice:herd_notice)
    run

(* Run 2's frames at the door: Arven left, Nemona and Penny right, 0.8 to 1.1 s
   ahead; running, Nemona keeps beside the player for 3 s, then none is in
   view. *)
let friends () =
  [
    World.thing "arven" Companion { x = -0.6; y = 0.9 }
      ~motion:(Trail { lag_ms = 900.; side = -0.6 });
    World.thing "nemona" Companion { x = 0.3; y = 1.1 }
      ~motion:(Trail { lag_ms = 1000.; side = 0.5 });
    World.thing "penny" Companion { x = 1.0; y = 0.8 }
      ~motion:(Trail { lag_ms = 1300.; side = 0. });
  ]

let crowd g seed = herd g seed @ friends ()

(* A "!" run from 55 degrees or more off the line, as the console's 99.58 runs 1
   and 2 did 3 to 4 times each: a run counted once however many frames log it. *)
let wide_escape = 55.

let escape_deg line =
  try
    Scanf.sscanf line
      "Pokémon dodging: a Pokémon noticed us, running from it at %f deg"
      Option.some
  with Scanf.Scan_failure _ | End_of_file | Failure _ -> None

type realistic = { o : Run.outcome; wide : int; escapes : int; noticed : int }

let realistic ?(ambush = false) ?(pictures = measured_pictures g99_58) g seed =
  let w, landmarks = world ~ambush ~extra:(crowd g seed) g seed in
  let wide = ref 0 and escapes = ref 0 and last = ref None in
  let log ((w : World.t), line) =
    log (w, line);
    match escape_deg line with
    | Some deg ->
        if Option.is_none !last then incr escapes;
        if
          Float.abs deg >= wide_escape
          && Float.abs (Option.value !last ~default:0.) < wide_escape
        then incr wide;
        last := Some deg
    | None -> last := None
  in
  let o = Goal.play w ~avoid:true ~pushed:ambush ~pictures ~log ~landmarks g in
  write_trace ~label:"crowd" ~ambush seed o;
  let noticed =
    List.length
      (List.filter
         (fun (t : World.thing) -> Option.is_some t.noticed_at)
         w.things)
  in
  if debug then
    Printf.printf
      "  crowd seed %d: %s, friend %.1f s, escapes %d (wide %d), noticed %d, \
       battles %d\n"
      seed
      (if arrived o then "arrived" else "missed")
      (o.friend_ms /. 1000.) !escapes !wide noticed (List.length o.battles);
  { o; wide = !wide; escapes = !escapes; noticed }

(* A walk pressed against a friend for a second or more that ends short. *)
let friend_pressed r = r.o.friend_ms >= 1000. && not (arrived r.o)

let cause r =
  let o = r.o in
  if arrived o then "arrived"
  else if Option.is_some o.fell then "fell"
  else if friend_pressed r then "pressed against friends"
  else if o.wedged_ms >= 1000. then "wedged on rock"
  else if o.battles <> [] then "battle, ended off"
  else
    match o.failure with
    | Some f when String.length f >= 8 && String.sub f 0 8 = "approach" ->
        "approach failed"
    | Some f when String.length f >= 8 && String.sub f 0 8 = "keyframe" ->
        "walk-in failed"
    | Some f -> "failed: " ^ List.hd (String.split_on_char ' ' f)
    | None -> "ended off the spot"

let cause_table label rs =
  let causes = List.sort_uniq compare (List.map cause rs) in
  List.iter
    (fun c ->
      Printf.printf "  %s %s: %d\n" label c
        (List.length (List.filter (fun r -> cause r = c) rs)))
    causes

let test_crowd _ =
  let quiet = List.init seeds (realistic g99_58)
  and pushed = List.init seeds (realistic ~ambush:true g99_58) in
  let n f rs = List.length (List.filter f rs) in
  let wide rs = List.fold_left (fun s r -> s + r.wide) 0 rs in
  Printf.printf
    "99.58 among the herd and friends, %d seeds: arrived no battle %d | battle \
     push %d; pressed against friends %d | %d; wide escapes (>= %.0f deg) %.1f \
     | %.1f a run; battles %.1f | %.1f a run\n"
    seeds
    (n (fun r -> arrived r.o) quiet)
    (n (fun r -> arrived r.o) pushed)
    (n friend_pressed quiet) (n friend_pressed pushed) wide_escape
    (float_of_int (wide quiet) /. float_of_int seeds)
    (float_of_int (wide pushed) /. float_of_int seeds)
    (float_of_int
       (List.fold_left (fun s r -> s + List.length r.o.battles) 0 quiet)
    /. float_of_int seeds)
    (float_of_int
       (List.fold_left (fun s r -> s + List.length r.o.battles) 0 pushed)
    /. float_of_int seeds);
  let per f rs =
    float_of_int (List.fold_left (fun s r -> s + f r) 0 rs)
    /. float_of_int seeds
  in
  Printf.printf
    "  escapes from a \"!\" %.1f | %.1f a run, Pokémon noticing %.1f | %.1f\n"
    (per (fun r -> r.escapes) quiet)
    (per (fun r -> r.escapes) pushed)
    (per (fun r -> r.noticed) quiet)
    (per (fun r -> r.noticed) pushed);
  Printf.printf "  nav (no battle): %s\n  nav (battle push): %s\n"
    (Sv_meadow_sim.Nav_metrics.summary_text
       (List.map (fun r -> r.o.metrics) quiet))
    (Sv_meadow_sim.Nav_metrics.summary_text
       (List.map (fun r -> r.o.metrics) pushed));
  cause_table "no battle" quiet;
  cause_table "battle push" pushed

(* The herd left of a route that turns left (A1, A2): 10 s north, then 8 s at
   -60 degrees to the goal, on open ground with a drop 2.2 s right of the first
   straight, as the chasm's rim lies right of 99.58's first legs. Three of the
   herd stand 0.4 to 0.9 s left of the first straight's second half, as the
   console saw them left of 99.58's left-turning legs (most at -0.7 on leg 4),
   facing it, and notice the walk as the scenes file's Girafarig. The walk must not fall,
   must end within 1.5 s of the goal, and must not run from a "!" at 55 degrees
   or more. *)
let rim : World.hazard =
  {
    id = "rim";
    what = Drop;
    points = [ { x = 2.2; y = 1. }; { x = 2.2; y = 13. } ];
  }

(* The walk knows the rim as the plane would draw it. *)
let left_turn : R.t =
  {
    from = { x = 0.; y = 0. };
    from_heading = 0.;
    via = [ { x = 0.; y = 10. } ];
    goal = { x = -6.93; y = 14. };
    within = 1.;
    landmarks = [];
    approach = None;
    hazards =
      [
        {
          id = rim.id;
          kind = Drop;
          points =
            List.map (fun (p : World.vec) -> { R.x = p.x; y = p.y }) rim.points;
        };
      ];
  }

let left_herd seed =
  let rng = Random.State.make [| seed; 60 |] in
  List.mapi
    (fun i (x, y) ->
      World.thing
        (Printf.sprintf "left-%d" i)
        Herd
        { x = x +. jitter rng 0.2; y = y +. jitter rng 0.5 }
        ~facing:(90. +. jitter rng 20.)
        ~notice:herd_notice)
    [ (-0.5, 5.5); (-0.9, 7.); (-0.4, 8.5) ]

type scene_end = { scene_o : Run.outcome; scene_wide : int }

let left_turn_walk seed =
  let rng = Random.State.make [| seed; 61 |] in
  let w =
    World.make ~cam:World.measured
      ~speed:(1. +. jitter rng 0.03)
      ~herd_colour ~rng ~hazards:[ rim ] (left_herd seed)
  in
  let wide = ref 0 and last = ref 0. in
  let log ((w : World.t), line) =
    log (w, line);
    match escape_deg line with
    | Some deg ->
        if Float.abs deg >= wide_escape && Float.abs !last < wide_escape then
          incr wide;
        last := deg
    | None -> ()
  in
  let o = Goal.play w ~avoid:true ~pictures:[] ~log ~landmarks:[] left_turn in
  if debug then
    Printf.printf
      "  left-turn seed %d: ended (%.1f, %.1f), fell %s, wide %d, battles %d\n"
      seed o.ended.x o.ended.y
      (Option.value o.fell ~default:"-")
      !wide (List.length o.battles);
  { scene_o = o; scene_wide = !wide }

let scene_passes e =
  Option.is_none e.scene_o.fell
  && World.distance e.scene_o.ended
       { x = left_turn.goal.x; y = left_turn.goal.y }
     <= near
  && e.scene_wide = 0

let test_herd_left_of_left_turn _ =
  let ends = List.init seeds left_turn_walk in
  let n f = List.length (List.filter f ends) in
  let passed = n scene_passes in
  Printf.printf
    "herd left of a left-turning route: %d/%d pass (fell %d, wide escapes in \
     %d, ended off %d)\n"
    passed seeds
    (n (fun e -> Option.is_some e.scene_o.fell))
    (n (fun e -> e.scene_wide > 0))
    (n (fun e ->
         Option.is_none e.scene_o.fell
         && World.distance e.scene_o.ended
              { x = left_turn.goal.x; y = left_turn.goal.y }
            > near));
  assert_bool (Printf.sprintf "%d/%d" passed seeds) (passed >= goal_bar)

let test_fix_error _ =
  let before, _ = fix_errors ~sight:generous_sight g99_58 in
  let median, p90 = fix_errors g99_58 in
  Printf.printf
    "landmark fix error over %d pushes: median %.2f s, p90 %.2f s (landmarks \
     at any range: %.2f s)\n"
    seeds median p90 before;
  assert_bool (Printf.sprintf "median fix error %.2f s" median) (median <= 1.)

let () =
  run_test_tt_main
    ("sv meadow goal walk"
    >::: [
           "fidelity: console results reproduced" >:: test_fidelity;
           "goal walk arrives, replay misses" >:: test_goal_vs_replay;
           "landmark fix error" >:: test_fix_error;
           "99.58 among the herd and friends" >:: test_crowd;
           "herd left of a left-turning route" >:: test_herd_left_of_left_turn;
         ])

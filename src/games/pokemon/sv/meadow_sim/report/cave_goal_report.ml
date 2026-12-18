(* cave_goal_report PLANE SCENES SEEDS: runs Sv_walk.Goal_walk in the simulated
   world over every scene in SCENES with avoidance OFF and ON, reporting pass
   rate, arrivals, battles, falls, wedges, median end miss, walk XTM, and
   turns/run. *)
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene
module Goal = Sv_meadow_sim.Meadow_goal
module R = Sv_rules.Goal_route

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

let to_pt (v : World.vec) : R.point = { x = v.x; y = v.y }

let to_hazard (h : World.hazard) : R.hazard =
  let kind : R.hazard_kind =
    match h.what with Rock -> Rock | Drop -> Drop | Wall -> Wall
  in
  { id = h.id; kind; points = List.map to_pt h.points }

let landmark_of (j : Yojson.Basic.t) : R.landmark * Goal.landmark =
  let open Yojson.Basic.Util in
  let id = j |> member "id" |> to_string in
  let x = j |> member "x" |> to_number in
  let y = j |> member "y" |> to_number in
  let error = j |> member "error" |> to_number in
  let ref_ : Sv_rules.Keyframe_gate.reference =
    { image = id ^ ".png"; min_inliers = 16; scale = None; yaw_deg = None }
  in
  let mark : R.landmark =
    {
      id;
      at = { x; y };
      error;
      reference = ref_;
      at_deg = 0.;
      range_s = Some 12.;
      range_sd = Some 1.5;
    }
  in
  let sight : Goal.sight =
    {
      min_range = 2.0;
      max_range = 22.0;
      half_view_deg = Goal.half_view_deg;
      hit_rate = 0.85;
      false_rate = 0.02;
      false_deg = None;
      range_rel_sd = 0.12;
    }
  in
  (mark, { Goal.mark; truth = { x; y }; sight })

let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let median xs =
  let a = Array.of_list xs in
  Array.sort Float.compare a;
  let n = Array.length a in
  if n = 0 then Float.nan else a.(n / 2)

let run_scene (plane : Scene.plane) (goal : R.t) target landmarks ~seeds ~avoid
    (scene : Scene.scene) =
  let pass = ref 0 and arrived = ref 0 and battle = ref 0 in
  let fall = ref 0 and wedged = ref 0 and turns = ref 0 in
  let misses = ref [] and walk_s = ref [] in
  let human_s = R.length goal in
  for seed = 0 to seeds - 1 do
    let rng = Random.State.make [| seed; 2010 |] in
    let things = scene.things () in
    let w =
      World.make ~cam:World.measured
        ~speed:(1. +. jitter rng 0.03)
        ~herd_colour ~rng ~hazards:plane.hazards things
    in
    let o = Goal.play w ~avoid ~pushed:true ~landmarks goal in
    let miss = World.distance o.ended target in
    let ok_arr = Option.is_none o.fell && o.wedged_ms < 2000. && miss <= 1.5 in
    if ok_arr then incr arrived;
    if ok_arr && o.battles = [] then incr pass;
    if o.battles <> [] then incr battle;
    if Option.is_some o.fell then incr fall;
    if o.wedged_ms >= 2000. then (
      incr wedged;
      if
        Sys.getenv_opt "DEBUG_WEDGE" <> None
        && scene.name = "clean" && not avoid
      then
        Printf.printf "  [wedge seed %d] ended=(%.2f, %.2f) miss=%.2f\n%!" seed
          o.ended.x o.ended.y miss);
    turns := !turns + o.turns;
    misses := miss :: !misses;
    walk_s := (float_of_int (List.length o.trace) *. 0.05) :: !walk_s
  done;
  let tag = if avoid then "avoid" else "plain" in
  let med_s = median !walk_s in
  Printf.printf
    "%-20s %-5s pass %2d/%-2d arr %2d | bat %2d fall %2d wdg %2d | miss %4.1fs \
     | t %4.1fs (x%.2f) | turns %4.1f\n\
     %!"
    scene.name tag !pass seeds !arrived !battle !fall !wedged (median !misses)
    med_s (med_s /. human_s)
    (float_of_int !turns /. float_of_int seeds)

let build_goal (plane : Scene.plane) marks =
  match List.rev (List.map snd plane.waypoints) with
  | [] | [ _ ] -> None
  | target :: rev_prefix -> (
      match List.rev rev_prefix with
      | [] -> None
      | start :: via ->
          let goal : R.t =
            {
              from = to_pt start;
              from_heading = 0.;
              via = List.map to_pt via;
              goal = to_pt target;
              within = 0.5;
              landmarks = marks;
              approach = None;
              hazards = List.map to_hazard plane.hazards;
            }
          in
          Some (goal, target))

let run ~plane_file ~scenes_file ~seeds =
  let pj = Yojson.Basic.from_file plane_file in
  let plane = Scene.plane_of_json pj in
  let open Yojson.Basic.Util in
  let lms = pj |> member "landmarks" |> to_list |> List.map landmark_of in
  let marks = List.map fst lms and truth_lms = List.map snd lms in
  match build_goal plane marks with
  | None -> prerr_endline "plane needs at least 2 waypoints"
  | Some (goal, target) ->
      let scenes =
        Scene.scenes_of_json ~charge:0.8 (Yojson.Basic.from_file scenes_file)
      in
      List.iter
        (fun sc ->
          run_scene plane goal target truth_lms ~seeds ~avoid:false sc;
          run_scene plane goal target truth_lms ~seeds ~avoid:true sc)
        scenes

let () =
  match Array.to_list Sys.argv with
  | [ _; plane_file; scenes_file; seeds_s ] -> (
      match int_of_string_opt seeds_s with
      | Some seeds -> run ~plane_file ~scenes_file ~seeds
      | None -> prerr_endline "seeds must be an integer")
  | _ -> prerr_endline "usage: cave_goal_report PLANE SCENES SEEDS"

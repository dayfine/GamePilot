(* meadow_sim_report PLANE PLAN FIRST_LEG TARGET SEEDS [TRACE_DIR]: every scene of the
   simulated meadow, the plan's legs walked with and without avoidance. *)
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene

let arrive_within = 1.5
let wedged_most_ms = 500.

(* How often the herd probe returns each thing, per frame. Measured on real
   frames with the real reader: a Girafarig within 3 s of running in 9 frames
   of 10; a friend or an item's beam in about 1 of 100 (it was 8 of 10 for a
   friend before the reader left Scarlet's uniform orange out); a pale flyer
   never. *)
let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion -> 0.01
  | Item -> 0.01
  | Pale -> 0.

let jitter rng spread = Random.State.float rng (2. *. spread) -. spread

(* How far a run's camera turn rate is off the plan's, as a share. *)
let turn_spread = ref 0.13

let setting name ~default =
  Option.value ~default (Option.bind (Sys.getenv_opt name) float_of_string_opt)

(* The game's real camera pitch, when it is not the one the walk was fitted
   to (MEADOW_SIM_PITCH), and how many frames late a reading is
   (MEADOW_SIM_LAG, of 50 ms). *)
let pitch_deg = setting "MEADOW_SIM_PITCH" ~default:World.fitted.pitch_deg

(* How much the lawn falls for each second of running along the last leg
   (heading 48 degrees left): run c's Girafarig stood on lower ground, drawn
   level with the player's feet while five seconds ahead. *)
let fall = setting "MEADOW_SIM_FALL" ~default:0.

let tilt : World.vec =
  let leg = -48. *. Float.pi /. 180. in
  { x = -.fall *. sin leg; y = -.fall *. cos leg }

let lag_frames = int_of_float (setting "MEADOW_SIM_LAG" ~default:3.)

let world rng (plane : Scene.plane) (scene : Scene.scene) =
  let cam =
    {
      World.fitted with
      pitch_deg;
      turn_deg_per_ms =
        World.fitted.turn_deg_per_ms *. (1. +. jitter rng !turn_spread);
    }
  in
  let things = scene.things () in
  List.iter
    (fun (t : World.thing) ->
      match t.motion with
      | Follow _ -> ()
      | _ ->
          t.at <- { x = t.at.x +. jitter rng 0.3; y = t.at.y +. jitter rng 0.3 })
    things;
  World.make ~cam ~tilt
    ~speed:(1. +. jitter rng 0.03)
    ~camera:(jitter rng 2.) ~herd_colour ~rng ~hazards:plane.hazards things

type tally = {
  mutable pass : int;
  mutable battle : int;
  mutable fall : int;
  mutable wedged : int;
  mutable astray : int;
  mutable turns : int;
  mutable near : int;
  mutable near_seen : int;
  mutable false_sightings : int;
  mutable unseen_battles : int;
  mutable battles : int;
  mutable miss : float list;
}

let count (t : tally) target (o : Run.outcome) =
  let miss = World.distance o.ended target in
  let battle = o.battles <> [] and fall = Option.is_some o.fell in
  let wedged = o.wedged_ms > wedged_most_ms and astray = miss > arrive_within in
  if battle then t.battle <- t.battle + 1;
  if fall then t.fall <- t.fall + 1;
  if wedged then t.wedged <- t.wedged + 1;
  if astray then t.astray <- t.astray + 1;
  if not (battle || fall || wedged || astray) then t.pass <- t.pass + 1;
  t.turns <- t.turns + o.turns;
  t.near <- t.near + o.frames_wild_near;
  t.near_seen <- t.near_seen + o.frames_wild_near_seen;
  t.false_sightings <- t.false_sightings + o.false_sightings;
  t.battles <- t.battles + List.length o.battles;
  t.unseen_battles <-
    t.unseen_battles
    + List.length
        (List.filter (fun (b : Run.battle) -> b.seen_before = 0) o.battles);
  t.miss <- miss :: t.miss

let median l =
  match List.sort compare l with
  | [] -> Float.nan
  | s -> List.nth s (List.length s / 2)

let trace_json (o : Run.outcome) =
  `List
    (List.map (fun (p : World.vec) -> `List [ `Float p.x; `Float p.y ]) o.trace)

let run_scene plane legs target ~seeds ~trace_dir ~avoid (scene : Scene.scene) =
  let t =
    {
      pass = 0;
      battle = 0;
      fall = 0;
      wedged = 0;
      astray = 0;
      turns = 0;
      near = 0;
      near_seen = 0;
      false_sightings = 0;
      unseen_battles = 0;
      battles = 0;
      miss = [];
    }
  in
  for seed = 0 to seeds - 1 do
    let rng = Random.State.make [| seed; 20261215 |] in
    let w = world rng plane scene in
    let o = Run.play w ~avoid ~lag_frames legs in
    count t target o;
    match trace_dir with
    | Some dir when seed < 3 ->
        Yojson.Basic.to_file
          (Printf.sprintf "%s/%s.%s.%d.json" dir scene.name
             (if avoid then "avoid" else "plain")
             seed)
          (`Assoc
             [
               ("trace", trace_json o);
               ( "battles",
                 `List
                   (List.map
                      (fun (b : Run.battle) -> `String (b.leg ^ " " ^ b.with_))
                      o.battles) );
               ("fell", match o.fell with Some s -> `String s | None -> `Null);
             ])
    | _ -> ()
  done;
  Printf.printf
    "%-8s %-6s pass %3d/%d | battle %3d fall %3d wedged %3d astray %3d | end \
     miss med %.1f s | turns/run %4.1f | near wild seen %3.0f%% | false \
     sightings/run %5.1f | battles unseen %d/%d\n"
    scene.name
    (if avoid then "avoid" else "plain")
    t.pass seeds t.battle t.fall t.wedged t.astray (median t.miss)
    (float_of_int t.turns /. float_of_int seeds)
    (if t.near = 0 then Float.nan
     else 100. *. float_of_int t.near_seen /. float_of_int t.near)
    (float_of_int t.false_sightings /. float_of_int seeds)
    t.unseen_battles t.battles

let () =
  match Array.to_list Sys.argv with
  | _ :: plane :: plan :: first :: target :: seeds :: rest -> (
      let plane = Scene.plane_of_json (Yojson.Basic.from_file plane) in
      let rec from = function
        | (l : Run.leg) :: _ as legs when l.name = first -> legs
        | _ :: rest -> from rest
        | [] -> []
      in
      let legs = from (Scene.legs_of_json (Yojson.Basic.from_file plan)) in
      let trace_dir = match rest with d :: _ -> Some d | [] -> None in
      let charge =
        match rest with
        | _ :: c :: _ -> Option.value ~default:0.8 (float_of_string_opt c)
        | _ -> 0.8
      in
      (match rest with
      | _ :: _ :: t :: _ ->
          Option.iter (fun v -> turn_spread := v) (float_of_string_opt t)
      | _ -> ());
      match
        (List.assoc_opt target plane.waypoints, int_of_string_opt seeds)
      with
      | Some target, Some seeds ->
          List.iter
            (fun scene ->
              List.iter
                (fun avoid ->
                  run_scene plane legs target ~seeds ~trace_dir ~avoid scene)
                [ false; true ])
            (Scene.scenes ~charge)
      | _ -> prerr_endline "unknown target waypoint or seed count")
  | _ ->
      prerr_endline
        "usage: meadow_sim_report PLANE PLAN FIRST_LEG TARGET SEEDS [TRACE_DIR \
         [CHARGE_SPEED [TURN_SPREAD]]]"

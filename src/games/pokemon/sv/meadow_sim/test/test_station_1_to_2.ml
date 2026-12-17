(* Offline 50-seed simulation of the full Area Zero Research Station 1 ->
   Research Station 2 segment (99.60-area-zero-station-1-to-2-goal-walk) on
   area-zero-station-1-to-2-scaled.plane.json, with measured camera turn noise,
   speed jitter, plane + ramp hazards, and optional wild Pokémon herd. *)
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
let ramp_foot = { World.x = -67.0; y = 15.5 }

(* Human walkthrough baseline for Research Station 1 -> ramp foot
   (GamersPrey Scarlet smTTrRm2fbg 19:32-21:08 = 96 s minus 4 s item pickup). *)
let human_s1_to_ramp : Sv_meadow_sim.Nav_metrics.human_baseline =
  { total_s = 92.0; reversals = 10.0; pause_s = 4.0; jitter_deg_per_s = 10.0 }

(* Extra hazards along the rocky ramp and north wall beyond x = -43 so the
   offline sim catches falling off the ramp or running into the cliff wall
   beside Research Station 2. *)
let ramp_hazards : World.hazard list =
  [
    {
      id = "ramp-south-drop";
      what = Drop;
      points =
        [
          { x = -42.81; y = 8.68 };
          { x = -50.0; y = 11.5 };
          { x = -56.0; y = 12.0 };
        ];
    };
    {
      id = "ramp-north-cliff";
      what = Wall;
      points =
        [
          { x = -47.62; y = 20.92 };
          { x = -60.0; y = 21.5 };
          { x = -74.0; y = 21.0 };
          { x = -84.98; y = 19.69 };
        ];
    };
  ]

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

let plan_json =
  Yojson.Basic.from_file
    "../../programs/autostory/plans/20.06-area-zero-station-1-to-station-2.plan.json"

let goal_s2 =
  let open Yojson.Basic.Util in
  let e =
    List.find
      (fun e -> e |> member "id" |> to_string = "to_ramp_foot")
      (plan_json |> member "checkpoint" |> member "events" |> to_list)
  in
  match
    ( Sv_plan_format.action_of_plan ~game:"sv" "walk",
      Yojson.Safe.from_string (Yojson.Basic.to_string (member "args" e)) )
  with
  | Some read, `Assoc args -> (
      match read ~where:"to_ramp_foot." args with
      | Ok (Sv_rules.Action.Move (Walk { goal = Some g; _ })) -> g
      | _ -> assert_failure "expected goal walk in 20.06")
  | _ -> assert_failure "no walk decoder"

let perception = Yojson.Basic.from_file "area-zero-perception.json"

let measured_sight (l : R.landmark) : Goal.sight =
  let open Yojson.Basic.Util in
  match perception |> member "pictures" |> member l.reference.image with
  | `Null -> Goal.any_range
  | j ->
      {
        min_range =
          (match j |> member "min_range_s" with
          | `Null -> 0.
          | v -> to_number v);
        max_range = j |> member "max_range_s" |> to_number;
        half_view_deg = j |> member "half_view_deg" |> to_number;
        hit_rate = j |> member "hit_rate" |> to_number;
        false_rate = j |> member "false_rate" |> to_number;
        false_deg =
          (match j |> member "false_deg" with
          | `Null -> None
          | v -> Some (to_number v));
        range_rel_sd =
          (match j |> member "range_rel_sd" with
          | `Null -> 0.15
          | v -> to_number v);
      }

let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

let herd_notice : World.notice =
  {
    range = 2.0;
    half_cone = 35.;
    around = 1.0;
    charge_speed = 1.0;
    charge_ms = 1500.;
  }

(* Wild Pokémon scattered along the full 85 s corridor (terrace, slab, big
   tree, dirt trail, ramp foot, Station 2 lawn) matching live sightings. *)
let corridor_herd seed =
  let rng = Random.State.make [| seed; 960 |] in
  let spots =
    [
      (-2.5, 9.5);
      (-7.0, 12.8);
      (-12.5, 14.5);
      (-18.0, 17.8);
      (-24.0, 19.2);
      (-32.0, 20.0);
      (-41.0, 17.5);
      (-52.0, 16.8);
      (-65.0, 13.5);
    ]
  in
  List.mapi
    (fun i (x, y) ->
      World.thing (Printf.sprintf "az-%d" i) Herd
        { x = x +. jitter rng 1.8; y = y +. jitter rng 1.8 }
        ~facing:(Random.State.float rng 360.)
        ~notice:herd_notice)
    spots

let world ~with_herd seed =
  let rng = Random.State.make [| seed; 7960 |] in
  let landmarks =
    List.map
      (fun (m : R.landmark) ->
        let base, err =
          match List.assoc_opt m.id marks with
          | Some v -> v
          | None -> ({ World.x = m.at.x; y = m.at.y }, m.error)
        in
        let truth =
          {
            World.x = base.x +. jitter rng (err /. 3.);
            y = base.y +. jitter rng (err /. 3.);
          }
        in
        { Goal.mark = m; truth; sight = measured_sight m })
      goal_s2.landmarks
  in
  let things = if with_herd then corridor_herd seed else [] in
  let w =
    World.make ~cam:World.measured
      ~speed:(1. +. jitter rng 0.03)
      ~herd_colour ~rng
      ~hazards:(plane.hazards @ ramp_hazards)
      things
  in
  (w, landmarks)

(* Apron arrival zone at the foot of the rocky ramp: within 5.5 s of
   (-60.0, 16.2) where Station_huts sees Research Station 2's three huts
   and visually homes into the arrival cutscene dialog. *)
let s2_reach = 6.5

let arrived (o : Run.outcome) =
  Option.is_none o.fell && World.distance o.ended ramp_foot <= s2_reach

let dump_traces path outcomes =
  let trace_json (o : Run.outcome) =
    let step = max 1 (List.length o.trace / 80) in
    let sampled =
      List.filteri (fun i _ -> i mod step = 0) o.trace
      @ match List.rev o.trace with last :: _ -> [ last ] | [] -> []
    in
    `Assoc
      [
        ("arrived", `Bool (arrived o));
        ("fell", `Bool (Option.is_some o.fell));
        ("battles", `Int (List.length o.battles));
        ( "points",
          `List
            (List.map
               (fun (p : World.vec) -> `List [ `Float p.x; `Float p.y ])
               sampled) );
      ]
  in
  let json = `Assoc [ ("traces", `List (List.map trace_json outcomes)) ] in
  Yojson.Basic.to_file path json

let run_suite ~label ~with_herd seeds =
  let outcomes =
    List.init seeds (fun seed ->
        let w, landmarks = world ~with_herd seed in
        Goal.play w ~avoid:true ~pushed:false ~pictures:[] ~landmarks goal_s2)
  in
  let n f = List.length (List.filter f outcomes) in
  let dists =
    List.sort Float.compare
      (List.map
         (fun (o : Run.outcome) -> World.distance o.ended ramp_foot)
         outcomes)
  in
  let med = List.nth dists (seeds / 2)
  and p90 = List.nth dists (seeds * 9 / 10) in
  let battles =
    float_of_int
      (List.fold_left
         (fun s (o : Run.outcome) -> s + List.length o.battles)
         0 outcomes)
    /. float_of_int seeds
  in
  let ms = List.map (fun (o : Run.outcome) -> o.metrics) outcomes in
  Printf.printf
    "station 1 -> 2 (%s, %d seeds): arrived %d/%d (<= %.1f s), fell %d, wedged \
     %d, battles %.2f/run, miss med %.1f s p90 %.1f s\n\
    \  nav: %s\n\
    \  %s\n"
    label seeds (n arrived) seeds s2_reach
    (n (fun o -> Option.is_some o.fell))
    (n (fun o -> o.wedged_ms >= 1000.))
    battles med p90
    (Sv_meadow_sim.Nav_metrics.summary_text ms)
    (Sv_meadow_sim.Nav_metrics.xtm_summary_text ~baseline:human_s1_to_ramp ms);
  outcomes

let test_station_1_to_2 _ =
  let seeds = 50 in
  let quiet = run_suite ~label:"quiet" ~with_herd:false seeds in
  let herd = run_suite ~label:"with herd" ~with_herd:true seeds in
  (match Sys.getenv_opt "GAMEPILOT_S2_TRACE_OUT" with
  | Some path -> dump_traces path herd
  | None -> ());
  assert_bool "quiet arrival >= 45/50"
    (List.length (List.filter arrived quiet) >= 45);
  assert_bool "herd arrival >= 38/50"
    (List.length (List.filter arrived herd) >= 38)

let () =
  run_test_tt_main
    ("sv station 1 to 2"
    >::: [ "99.60 reaches Station 2 offline" >:: test_station_1_to_2 ])

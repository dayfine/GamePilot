(* meadow_sim_report PLANE PLAN SCENES FIRST_LEG TARGET SEEDS [CHARGE
   [TURN_SPREAD [TRACE_DIR]]]: every scene of the scenes file, the plan's legs
   from FIRST_LEG walked with and without avoidance. MEADOW_SIM_PITCH,
   MEADOW_SIM_FALL and MEADOW_SIM_LAG vary the game's camera pitch, the lawn's
   fall along the last leg, and the readings' lag in frames; MEADOW_SIM_CURIOUS
   off hides the "?" marks from the walk; MEADOW_SIM_EDGES on shows it where
   the ground ends by sector, and MEADOW_SIM_DRIFT turns every leg's sticks by
   that many degrees. *)
module Eval = Sv_meadow_sim.Meadow_eval
module Scene = Sv_meadow_sim.Meadow_scene

let setting name ~default =
  Option.value ~default (Option.bind (Sys.getenv_opt name) float_of_string_opt)

let settings turn_spread : Eval.settings =
  {
    pitch_deg = setting "MEADOW_SIM_PITCH" ~default:Eval.fitted.pitch_deg;
    fall = setting "MEADOW_SIM_FALL" ~default:0.;
    lag_frames =
      int_of_float
        (setting "MEADOW_SIM_LAG"
           ~default:(float_of_int Eval.fitted.lag_frames));
    turn_spread;
    noise =
      (if Sys.getenv_opt "MEADOW_SIM_NOISE" = Some "console" then
         Sv_meadow_sim.Meadow_noise.console
       else Sv_meadow_sim.Meadow_noise.quiet);
    fled_camera = Sys.getenv_opt "MEADOW_SIM_FLED_CAMERA" = Some "random";
    reaim = Sys.getenv_opt "MEADOW_SIM_REAIM" <> Some "off";
    curious = Sys.getenv_opt "MEADOW_SIM_CURIOUS" <> Some "off";
    edges = Sys.getenv_opt "MEADOW_SIM_EDGES" = Some "on";
    drift_deg = setting "MEADOW_SIM_DRIFT" ~default:0.;
  }

let rec from first = function
  | (l : Sv_meadow_sim.Meadow_run.leg) :: _ as legs when l.name = first -> legs
  | _ :: rest -> from first rest
  | [] -> []

let default_charge = 0.8
let default_spread = 0.13

let opt_float l i ~default =
  Option.value ~default (Option.bind (List.nth_opt l i) float_of_string_opt)

let both plane legs ~target ~seeds ?trace_dir s scene =
  List.iter
    (fun avoid ->
      Eval.run plane legs ~target ~seeds ?trace_dir s ~avoid scene
      |> Eval.line |> print_endline)
    [ false; true ]

let report ~plane ~plan ~scenes ~first ~target ~seeds rest =
  let plane = Scene.plane_of_json (Yojson.Basic.from_file plane) in
  let legs = from first (Scene.legs_of_json (Yojson.Basic.from_file plan)) in
  let charge = opt_float rest 0 ~default:default_charge in
  let s = settings (opt_float rest 1 ~default:default_spread) in
  let trace_dir = List.nth_opt rest 2 in
  let scenes = Scene.scenes_of_json ~charge (Yojson.Basic.from_file scenes) in
  match (List.assoc_opt target plane.waypoints, int_of_string_opt seeds) with
  | Some target, Some seeds ->
      List.iter (both plane legs ~target ~seeds ?trace_dir s) scenes
  | _ -> prerr_endline "unknown target waypoint or seed count"

let () =
  match Array.to_list Sys.argv with
  | _ :: plane :: plan :: scenes :: first :: target :: seeds :: rest ->
      report ~plane ~plan ~scenes ~first ~target ~seeds rest
  | _ ->
      prerr_endline
        "usage: meadow_sim_report PLANE PLAN SCENES FIRST_LEG TARGET SEEDS \
         [CHARGE [TURN_SPREAD [TRACE_DIR]]]"

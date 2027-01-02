module Estimate = Sv_place.Walk_estimate

type event =
  | Picture of Effects.measurements
  | Battle_began of float
  | Fled of float

let at_ms = function
  | Picture m -> m.t_ms
  | Battle_began at_ms | Fled at_ms -> at_ms

type worked_out = { asked_ms : float; start_ms : float }

type stretch =
  | Moves of Sv_rules.Walk_args.stick_move list
  | Path of Sv_ways.Planned_path.t

type run = { stretch : stretch; worked_out : worked_out }

type answer =
  | Nothing_new
  | Unknown of string
  | Run of run
  | Give_up of string
  | At_the_end

let camera_still_turns = Unknown "the camera is still being turned"

type camera = {
  probes : Wire.probe_spec list;
  on : event -> camera;
  wish :
    Estimate.t ->
    on_level_ground:(t_ms:float -> bool) ->
    downhill:bool ->
    t_ms:float ->
    start_ms:float ->
    Sv_ways.Path_sticks.camera_wish * camera;
}

type t = {
  probes : Wire.probe_spec list;
  on : Estimate.t -> event -> told;
  course : Estimate.t -> t_ms:float -> float option;
  on_level_ground : Estimate.t -> t_ms:float -> bool;
  downhill : bool;
  beside : Sv_rules.Route_legs.beside;
  ground : Sv_avoid.Rock_room.points;
  companions : bool;
  camera : camera;
}

and told = { answer : answer; estimate : Estimate.t; next : t }

let probes t = t.probes @ t.camera.probes

let hears t estimate event =
  let camera = t.camera.on event in
  let told = t.on estimate event in
  { told with next = { told.next with camera } }

let camera_wish t estimate ~t_ms ~start_ms =
  let on_level_ground = t.on_level_ground estimate in
  let wish, camera =
    t.camera.wish estimate ~on_level_ground ~downhill:t.downhill ~t_ms ~start_ms
  in
  (wish, { t with camera })

let rec camera_left_alone =
  {
    probes = [];
    on = (fun _ -> camera_left_alone);
    wish =
      (fun _ ~on_level_ground:_ ~downhill:_ ~t_ms:_ ~start_ms:_ ->
        (Sv_ways.Path_sticks.As_it_is, camera_left_alone));
  }

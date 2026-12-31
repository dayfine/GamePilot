open Sv_readers

let ( let* ) = Result.bind

type templates = {
  north : string;
  exit : string;
  rotate : string;
  pokecenter : string;
  fast_travel : string;
  gym_ice : string;
  objective_marker : string;
  wild_ball : string;
}

let read = Repo_io.Repo_files.read_bytes

let read_templates ~language =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read (Map_screen.rotate_template ~language) in
  let* pokecenter = read Map_pokecenter_icons.template in
  let* fast_travel = read Map_fast_travel_icons.template in
  let* gym_ice = read Minimap_gym_icon.template in
  let* objective_marker = read Minimap_objective_marker.template in
  let* wild_ball = read Wild_ball_button.template in
  Ok
    {
      north;
      exit;
      rotate;
      pokecenter;
      fast_travel;
      gym_ice;
      objective_marker;
      wild_ball;
    }

let map_shown m =
  match Map_screen.read m with
  | Map_screen.Fixed | Map_screen.Rotating -> true
  | Map_screen.Not_shown | Map_screen.Tutorial -> false

(* A new frame that shows the map, waited for as {!Switch.Fresh_frame} waits,
   else the latest one: a frame that misses the map is passed over. *)
let map_frame () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:Switch.Fresh_frame.wait_ms
      (fun (m : Effects.measurements) -> m.t_ms > t0 && map_shown m)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

let read_on_map probes read () =
  Option.bind (Effects.with_probes probes map_frame) (fun m ->
      if map_shown m then Some (read m) else None)

let read_pokecenter_icons ~picture t () =
  let template = Effects.upload_template t.pokecenter in
  read_on_map
    (Map_pokecenter_icons.probes ~picture ~template)
    Map_pokecenter_icons.read ()

let read_fast_travel_icons ~picture t () =
  let upload = Effects.upload_template in
  read_on_map
    (Map_fast_travel_icons.probes ~picture ~template:(upload t.fast_travel)
    @ Map_pokecenter_icons.probes ~picture ~template:(upload t.pokecenter))
    Map_fast_travel_icons.read_away_from_centres ()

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
  destination_marker : string;
  destination_marker_yellow : string;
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
  let* destination_marker = read Minimap_destination_marker.template in
  let* destination_marker_yellow =
    read Minimap_destination_marker.yellow_template
  in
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
      destination_marker;
      destination_marker_yellow;
    }

let read_fast_travel_icons ~picture t () =
  let upload = Effects.upload_template in
  Effects.with_probes
    (Map_fast_travel_icons.probes ~picture ~template:(upload t.fast_travel)
    @ Map_pokecenter_icons.probes ~picture ~template:(upload t.pokecenter))
    (fun () -> Switch.Fresh_frame.read ())
  |> Option.fold ~none:[] ~some:Map_fast_travel_icons.read_away_from_centres

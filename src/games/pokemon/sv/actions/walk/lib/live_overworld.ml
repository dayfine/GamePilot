open Sv_readers

let ( let* ) = Result.bind

type templates = {
  north : string;
  exit : string;
  rotate : string;
  pokecenter : string;
  fast_travel : string;
  gym_ice : string;
}

let read = Repo_io.Repo_files.read_bytes

let read_templates ~language =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read (Map_screen.rotate_template ~language) in
  let* pokecenter = read Map_pokecenter_icons.template in
  let* fast_travel = read Map_fast_travel_icons.template in
  let* gym_ice = read Minimap_gym_icon.template in
  Ok { north; exit; rotate; pokecenter; fast_travel; gym_ice }

let read_fast_travel_icons ~picture t () =
  let upload = Effects.upload_template in
  Effects.with_probes
    (Map_fast_travel_icons.probes ~picture ~template:(upload t.fast_travel)
    @ Map_pokecenter_icons.probes ~picture ~template:(upload t.pokecenter))
    (fun () -> Switch.Fresh_frame.read ())
  |> Option.fold ~none:[] ~some:Map_fast_travel_icons.read_away_from_centres

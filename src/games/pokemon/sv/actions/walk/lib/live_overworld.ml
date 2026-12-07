open Sv_readers

let ( let* ) = Result.bind

type templates = {
  north : string;
  exit : string;
  rotate : string;
  pokecenter : string;
}

let read = Repo_io.Repo_files.read_bytes

let read_templates ~language =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read (Map_screen.rotate_template ~language) in
  let* pokecenter = read Map_pokecenter_icons.template in
  Ok { north; exit; rotate; pokecenter }

open Sv_readers

let ( let* ) = Result.bind

type templates = { north : string; exit : string; rotate : string }

let read = Repo_io.Repo_files.read_bytes

let read_templates () =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read Map_screen.rotate_template in
  Ok { north; exit; rotate }

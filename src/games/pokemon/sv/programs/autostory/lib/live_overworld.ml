open Sv_readers

let ( let* ) = Result.bind

type templates = { north : string; exit : string; rotate : string }

let read = Repo_io.Repo_files.read_bytes

let read_templates () =
  let* north = read Radar_north.template in
  let* exit = read Map_screen.exit_template in
  let* rotate = read Map_screen.rotate_template in
  Ok { north; exit; rotate }

let fresh_frame_ms = 500

let fresh () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:fresh_frame_ms (fun (m : Effects.measurements) ->
        m.t_ms > t0)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

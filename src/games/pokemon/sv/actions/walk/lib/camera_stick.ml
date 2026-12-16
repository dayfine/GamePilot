let ( let* ) = Result.bind
let full_turn_deg = 360.

(* [deg] turned into 0 to under 360, clockwise. *)
let clockwise_deg deg =
  Float.rem (Float.rem deg full_turn_deg +. full_turn_deg) full_turn_deg

let stick_deg ~camera ~heading = clockwise_deg (heading -. camera)

let hold_toward ~read_camera_heading ~face ~hold ~log ~heading ~hold_ms =
  match read_camera_heading () with
  | Some camera ->
      let deg = stick_deg ~camera ~heading in
      log (Printf.sprintf "camera %.1f, stick %.1f deg off it." camera deg);
      Ok (hold ~stick_deg:deg ~hold_ms)
  | None ->
      let* () = face ~heading_deg:heading in
      Ok (hold ~stick_deg:0. ~hold_ms)

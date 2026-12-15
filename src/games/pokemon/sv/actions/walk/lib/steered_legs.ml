module Walk = Sv_rules.Walk_args

let camera_heading (steps : Camera_turn.game_steps) ~fallback_deg =
  match steps.read_north () with
  | Some n ->
      let h = Camera_turn.heading_of_north_angle n in
      steps.log (Printf.sprintf "camera at %.1f deg, no turn." h);
      Ok h
  | None ->
      steps.log
        (Printf.sprintf "no N read: turning the camera to %.0f deg."
           fallback_deg);
      Result.map
        (fun () -> fallback_deg)
        (Camera_turn.face steps ~heading_deg:fallback_deg)

let move ~camera_deg (l : Walk.leg) : Walk.stick_move =
  let x, y = Sv_rules.Glide.steer ~face:camera_deg l.angle_deg in
  {
    x;
    y;
    right_stick = (0., 0.);
    hold_ms = l.walk_ms;
    jump = false;
    dash = false;
  }

let moves legs ~camera_deg = List.map (move ~camera_deg) legs

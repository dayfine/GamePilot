type error = Off_picture | Aim of Camera_aim.error

let error_code = function
  | Off_picture -> "landmark_off_picture"
  | Aim e -> Camera_aim.error_code e

let error_detail (landmark : Camera_aim.landmark) = function
  | Off_picture -> landmark.template ^ "'s area is outside the game picture"
  | Aim e -> Camera_aim.error_detail landmark e

(* The camera keeps swinging a moment after the stick is let go. *)
let camera_settle_ms = 300

let turn ~x ~hold_ms =
  match Wire.stick x 0. with
  | Error _ -> ()
  | Ok right_stick ->
      ignore
        (Effects.submit
           [ Wire.press ~right_stick ~hold_ms ~cooldown_ms:camera_settle_ms [] ])

let probe_id (landmark : Camera_aim.landmark) = "landmark:" ^ landmark.template

let area (landmark : Camera_aim.landmark) : Native_box.t =
  {
    x = landmark.area.x;
    y = landmark.area.y;
    w = landmark.area.w;
    h = landmark.area.h;
  }

let left_px (landmark : Camera_aim.landmark) m =
  match Effects.probe m (probe_id landmark) with
  | Some (Wire.Template_match { score; x; _ }) when score <= landmark.max_score
    ->
      Some
        (int_of_float (Float.round (x *. float_of_int Native_box.frame_width)))
  | _ -> None

let align ~picture ~log ~template_png rate landmark =
  match Native_box.probe_box ~picture (area landmark) with
  | None -> Error Off_picture
  | Some box ->
      let template = Effects.upload_template template_png in
      let probe =
        Wire.template_match_probe ~id:(probe_id landmark) ~box ~delivery:Latest
          ~template ()
      in
      let read_left_px () =
        Option.bind (Fresh_frame.read ()) (left_px landmark)
      in
      Effects.with_probes [ probe ] (fun () ->
          Camera_aim.align { read_left_px; turn; log } rate landmark)
      |> Result.map_error (fun e -> Aim e)

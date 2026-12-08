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

let to_px x =
  int_of_float (Float.round (x *. float_of_int Native_box.frame_width))

(* The best placement whatever its score: [Camera_aim] decides if it is the
   landmark. *)
let sighting (landmark : Camera_aim.landmark) m : Camera_aim.sighting option =
  match Effects.probe m (probe_id landmark) with
  | Some
      (Wire.Template_match { score; x; _ } | Wire.Template_ncc { score; x; _ })
    ->
      Some { left_px = to_px x; score }
  | _ -> None

let probe (landmark : Camera_aim.landmark) ~box ~template =
  let id = probe_id landmark in
  match landmark.matcher with
  | Colour_mse _ ->
      Wire.template_match_probe ~id ~box ~delivery:Latest ~template ()
  | Grey_ncc _ -> Wire.template_ncc_probe ~id ~box ~delivery:Latest ~template

let align ~picture ~log ~template_png rate landmark =
  match Native_box.probe_box ~picture (area landmark) with
  | None -> Error Off_picture
  | Some box ->
      let template = Effects.upload_template template_png in
      let read_sighting () =
        Option.bind (Fresh_frame.read ()) (sighting landmark)
      in
      Effects.with_probes
        [ probe landmark ~box ~template ]
        (fun () -> Camera_aim.align { read_sighting; turn; log } rate landmark)
      |> Result.map_error (fun e -> Aim e)

type error = Off_picture | Not_png | Aim of Camera_aim.error

let error_code = function
  | Off_picture -> "landmark_off_picture"
  | Not_png -> "landmark_template_not_png"
  | Aim e -> Camera_aim.error_code e

let error_detail (landmark : Camera_aim.landmark) = function
  | Off_picture -> landmark.template ^ "'s area is outside the game picture"
  | Not_png -> landmark.template ^ " is not a PNG"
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

(* Scale 1.0 keeps the id it had before scales. *)
let probe_id (landmark : Camera_aim.landmark) scale =
  if scale = 1. then "landmark:" ^ landmark.template
  else Printf.sprintf "landmark:%s@%g" landmark.template scale

let area (landmark : Camera_aim.landmark) : Native_box.t =
  {
    x = landmark.area.x;
    y = landmark.area.y;
    w = landmark.area.w;
    h = landmark.area.h;
  }

let to_px x =
  int_of_float (Float.round (x *. float_of_int Native_box.frame_width))

(* The template PNG is in game pixels, and a Switch game's picture is 1920
   wide. *)
let scaled_width ~template_w scale =
  int_of_float (Float.round (float_of_int template_w *. scale))

(* The best placement at a scale whatever its score: [Camera_aim] picks the
   scale and decides if it is the landmark. *)
let sighting (landmark : Camera_aim.landmark) ~template_w m scale :
    Camera_aim.sighting option =
  let width_px = scaled_width ~template_w scale in
  match Effects.probe m (probe_id landmark scale) with
  | Some
      (Wire.Template_match { score; x; _ } | Wire.Template_ncc { score; x; _ })
    ->
      Some { scale; left_px = to_px x; width_px; score }
  | _ -> None

let sightings (landmark : Camera_aim.landmark) ~template_w m =
  List.filter_map
    (sighting landmark ~template_w m)
    (Camera_aim.scales landmark.matcher)

let probe (landmark : Camera_aim.landmark) ~box ~template scale =
  let id = probe_id landmark scale in
  match landmark.matcher with
  | Colour_mse _ ->
      Wire.template_match_probe ~id ~box ~delivery:Latest ~template ()
  | Grey_ncc _ ->
      Wire.template_ncc_probe ~scale ~id ~box ~delivery:Latest ~template ()

type watch = {
  probes : Wire.probe_spec list;
  read : Effects.measurements -> Camera_aim.sighting list;
}

let watch_at (landmark : Camera_aim.landmark) ~box ~template_png ~template_w =
  let template = Effects.upload_template template_png in
  let probes =
    List.map
      (probe landmark ~box ~template)
      (Camera_aim.scales landmark.matcher)
  in
  { probes; read = sightings landmark ~template_w }

let watch ~picture ~template_png (landmark : Camera_aim.landmark) =
  match
    ( Native_box.probe_box ~picture (area landmark),
      Png_encoding.width template_png )
  with
  | None, _ -> Error Off_picture
  | _, None -> Error Not_png
  | Some box, Some template_w ->
      Ok (watch_at landmark ~box ~template_png ~template_w)

let align ~picture ~log ~template_png rate (landmark : Camera_aim.landmark) =
  match
    ( Native_box.probe_box ~picture (area landmark),
      Png_encoding.width template_png )
  with
  | None, _ -> Error Off_picture
  | _, None -> Error Not_png
  | Some box, Some template_w ->
      let template = Effects.upload_template template_png in
      let read_sightings () =
        Option.fold ~none:[]
          ~some:(sightings landmark ~template_w)
          (Fresh_frame.read ())
      in
      Effects.with_probes
        (List.map
           (probe landmark ~box ~template)
           (Camera_aim.scales landmark.matcher))
        (fun () -> Camera_aim.align { read_sightings; turn; log } rate landmark)
      |> Result.map_error (fun e -> Aim e)

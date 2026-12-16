type error = Off_picture | Not_png | Not_template | Aim of Camera_aim.error

let error_code = function
  | Off_picture -> "landmark_off_picture"
  | Not_png -> "landmark_template_not_png"
  | Not_template -> "landmark_not_template"
  | Aim e -> Camera_aim.error_code e

let error_detail (landmark : Camera_aim.landmark) = function
  | Off_picture -> landmark.template ^ "'s area is outside the game picture"
  | Not_png -> landmark.template ^ " is not a PNG"
  | Not_template -> landmark.template ^ " is read by colour, not a template"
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

(* [ncc] is false for colour difference; {!template_box} keeps colour
   readers out. *)
let probe (landmark : Camera_aim.landmark) ~ncc ~box ~template scale =
  let id = probe_id landmark scale in
  if ncc then
    Wire.template_ncc_probe ~scale ~id ~box ~delivery:Latest ~template ()
  else Wire.template_match_probe ~id ~box ~delivery:Latest ~template ()

type watch = {
  probes : Wire.probe_spec list;
  read : Effects.measurements -> Camera_aim.sighting list;
}

let watch_at (landmark : Camera_aim.landmark) ~ncc ~box ~template_png
    ~template_w =
  let template = Effects.upload_template template_png in
  let probes =
    List.map
      (probe landmark ~ncc ~box ~template)
      (Camera_aim.scales landmark.matcher)
  in
  { probes; read = sightings landmark ~template_w }

let ncc_of = function
  | Camera_aim.Colour_mse _ -> Ok false
  | Grey_ncc _ -> Ok true
  | Colour_reader -> Error Not_template

let watch ~picture ~template_png (landmark : Camera_aim.landmark) =
  match
    ( ncc_of landmark.matcher,
      Native_box.probe_box ~picture (area landmark),
      Png_encoding.width template_png )
  with
  | Error e, _, _ -> Error e
  | _, None, _ -> Error Off_picture
  | _, _, None -> Error Not_png
  | Ok ncc, Some box, Some template_w ->
      Ok (watch_at landmark ~ncc ~box ~template_png ~template_w)

let align_watch ~log rate landmark w =
  let read_sightings () =
    Option.fold ~none:[] ~some:w.read (Fresh_frame.read ())
  in
  Effects.with_probes w.probes (fun () ->
      Camera_aim.align { read_sightings; turn; log } rate landmark)
  |> Result.map_error (fun e -> Aim e)

let align ~picture ~log ~template_png rate landmark =
  Result.bind
    (watch ~picture ~template_png landmark)
    (align_watch ~log rate landmark)

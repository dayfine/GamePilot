let template_path =
  "third_party/Packages/Resources/PokemonSV/Buttons/LStick.png"

let minimum_area_px = 50.
let max_rmsd = 90.
let hold_ms = 250.
let gray value = (value, value, value)
let min_channel = 128
let max_channel = 255
let white = Wire.Blob_find.{ low = gray min_channel; high = gray max_channel }

(* WaterfillTemplateMatcher's largest component in LStick.png covers 528 of
   the 32 x 24 pixels (template filter 0xff808008..0xffffffff, min area 100). *)
let template_width = 32.
let template_height = 24.
let template_area = 528.
let template_aspect = template_width /. template_height
let template_fill = template_area /. (template_width *. template_height)
let lower_ratio = 0.80
let upper_ratio = 1.25
let within_ratio ratio = lower_ratio <= ratio && ratio <= upper_ratio

type bounds = {
  left : float;
  top : float;
  right : float;
  bottom : float;
  x_scale : float;
  y_scale : float;
}

type t = { probe : Wire.probe_spec; bounds : bounds }

let edges (b : Wire.backend) (box : Wire.box) =
  let x_scale = float_of_int b.width /. float_of_int b.game_width
  and y_scale = float_of_int b.height /. float_of_int b.game_height in
  let x fraction = Float.round (fraction *. float_of_int b.width)
  and y fraction = Float.round (fraction *. float_of_int b.height) in
  {
    left = x box.x;
    top = y box.y;
    right = x (box.x +. box.w);
    bottom = y (box.y +. box.h);
    x_scale;
    y_scale;
  }

let valid_picture (b : Wire.backend) =
  Switch.Picture_box.native b.viewport
  && b.width > 0 && b.height > 0 && b.game_width > 0 && b.game_height > 0

let make ~(backend : Wire.backend) ~template ~id box =
  if not (valid_picture backend) then
    Error "SV white-button detection requires a native viewport with dimensions"
  else
    let game_pixels =
      float_of_int backend.game_width *. float_of_int backend.game_height
    and frame_pixels =
      float_of_int backend.width *. float_of_int backend.height
    in
    let min_area = max 1. (minimum_area_px *. game_pixels /. frame_pixels) in
    Result.map
      (fun params ->
        {
          probe = Wire.find_probe ~template ~id ~box ~delivery:Every params;
          bounds = edges backend box;
        })
      (Wire.Blob_find.params ~filters:[ white ] ~min_area ())

let probe t = t.probe

let matches bounds (b : Wire.Blob_find.blob) =
  let x v = Float.round (v *. bounds.x_scale)
  and y v = Float.round (v *. bounds.y_scale) in
  x b.x > bounds.left
  && y b.y > bounds.top
  && x (b.x +. b.w) < bounds.right
  && y (b.y +. b.h) < bounds.bottom
  && within_ratio (template_aspect *. b.h /. b.w)
  && within_ratio (b.fill /. template_fill)
  && Option.fold ~none:false ~some:(fun score -> score < max_rmsd) b.score

type state = Shown | Gone

let read t expected m =
  match Effects.probe m t.probe.id with
  | Some (Wire.Find { blobs }) ->
      let shown = List.exists (matches t.bounds) blobs in
      if shown = (expected = Shown) then Some () else None
  | _ -> None

let watcher t expected =
  let held = Screen_graph.Held_screen.held hold_ms (read t expected) in
  fun m -> Option.is_some (held m)

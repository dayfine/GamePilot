let left_id = "sv.visual_stall.left"
let right_id = "sv.visual_stall.right"

(* Two bands of the ground beside the player, who runs in the middle. The right
   one ends higher: the minimap is below it, and reaches into its corner. *)
let left_box : Wire.box = { x = 0.12; y = 0.58; w = 0.26; h = 0.30 }
let right_box : Wire.box = { x = 0.62; y = 0.58; w = 0.26; h = 0.24 }
let flow_scale = 0.33
let flow_min_dt_ms = 180.
let ms_per_s = 1000.

let sub_box (picture : Wire.box) (rel : Wire.box) : Wire.box =
  {
    x = picture.x +. (rel.x *. picture.w);
    y = picture.y +. (rel.y *. picture.h);
    w = rel.w *. picture.w;
    h = rel.h *. picture.h;
  }

let probes ~picture =
  List.filter_map Result.to_option
    [
      Wire.motion_flow_probe ~scale:flow_scale ~min_dt_ms:flow_min_dt_ms
        ~id:left_id ~box:(sub_box picture left_box) ~delivery:Every ();
      Wire.motion_flow_probe ~scale:flow_scale ~min_dt_ms:flow_min_dt_ms
        ~id:right_id
        ~box:(sub_box picture right_box)
        ~delivery:Every ();
    ]

(* C++ core.motion_flow@1 reports displacement per [dt_ms] interval; normalise
   to pictures a second. *)
let band (m : Effects.measurements) id =
  match List.assoc_opt id m.probes with
  | Some (Wire.Motion_flow mf) when mf.dt_ms > 0. ->
      Some
        {
          Sv_avoid.Visual_stall.speed_per_s = mf.speed *. ms_per_s /. mf.dt_ms;
          response = mf.response;
        }
  | _ -> None

let bands m : Sv_avoid.Visual_stall.bands =
  { left = band m left_id; right = band m right_id }

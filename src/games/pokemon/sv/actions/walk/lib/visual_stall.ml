type t = { since_ms : float option; read_ms : float }
type verdict = Moving | Stalled of int

let stall_ms = 1000
let left_id = "sv.visual_stall.left"
let right_id = "sv.visual_stall.right"

(* Two lower-ground bands (x=12%..38% and 62%..88%, y=58%..88%) avoiding the
   centred player sprite and the bottom-right minimap. *)
let left_box : Wire.box = { x = 0.12; y = 0.58; w = 0.26; h = 0.30 }
let right_box : Wire.box = { x = 0.62; y = 0.58; w = 0.26; h = 0.24 }
let flow_scale = 0.33
let flow_min_dt_ms = 180.
let min_response = 0.6
let peak_response = 0.65
let ms_per_s = 1000.

(* C++ core.motion_flow@1 reports displacement per [dt_ms] interval; normalise
   to picture widths/s. Moving grass runs 0.02..0.35/s, or reads as still with at
   least one band's response low, on dark grass with subtitles over the other
   band too. Wedged on a rock or cliff it runs < 0.015/s with both bands
   locked. *)
let max_still_speed_per_s = 0.022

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

let create () = { since_ms = None; read_ms = Float.neg_infinity }

type band = { speed_per_s : float; response : float }
type bands = { left : band option; right : band option }

let unread = { left = None; right = None }

let band (m : Effects.measurements) id =
  match List.assoc_opt id m.probes with
  | Some (Wire.Motion_flow mf) when mf.dt_ms > 0. ->
      Some
        {
          speed_per_s = mf.speed *. ms_per_s /. mf.dt_ms;
          response = mf.response;
        }
  | _ -> None

let bands m = { left = band m left_id; right = band m right_id }

let band_text = function
  | None -> "not read"
  | Some b -> Printf.sprintf "%.4f widths/s at %.2f" b.speed_per_s b.response

let text { left; right } =
  Printf.sprintf "ground left %s, right %s" (band_text left) (band_text right)

let is_still b =
  b.response >= min_response && b.speed_per_s < max_still_speed_per_s

let still = function
  | { left = Some l; right = Some r } ->
      is_still l && is_still r
      && Float.max l.response r.response >= peak_response
  | { left = Some b; right = None } | { left = None; right = Some b } ->
      is_still b && b.response >= peak_response
  | { left = None; right = None } -> false

(* New sticks turn the probes on again, and their first result, for
   [flow_min_dt_ms] and a picture or two, has no motion to tell. *)
let warm_up_ms = 600.
let warming_up t ~t_ms = t_ms -. t.read_ms <= warm_up_ms

let judge t ~t_ms bands =
  let read = { t with read_ms = t_ms } in
  if bands = unread && warming_up t ~t_ms then (t, Moving)
  else if not (still bands) then ({ read with since_ms = None }, Moving)
  else
    match t.since_ms with
    | None -> ({ read with since_ms = Some t_ms }, Moving)
    | Some s ->
        let held = int_of_float (t_ms -. s) in
        (read, if held >= stall_ms then Stalled held else Moving)

let update t ~t_ms m = judge t ~t_ms (bands m)

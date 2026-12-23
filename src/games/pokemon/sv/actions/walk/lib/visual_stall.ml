type t = { since_ms : float option }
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
let min_response = 0.45
let peak_response = 0.65
let ms_per_s = 1000.

(* C++ core.motion_flow@1 reports displacement per [dt_ms] interval; normalise
   to picture widths/s. Moving grass runs 0.02..0.35/s (with at least one band
   low-response < 0.45); wedged rock/cliff runs < 0.015/s with both bands
   locked >= 0.45 and peak >= 0.65. *)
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

let create () = { since_ms = None }

let read_flow (m : Effects.measurements) id =
  match List.assoc_opt id m.probes with
  | Some (Wire.Motion_flow mf) when mf.dt_ms > 0. -> Some mf
  | _ -> None

let is_still (mf : Wire.Motion_flow.t) =
  let speed_per_s = mf.speed *. ms_per_s /. mf.dt_ms in
  mf.response >= min_response && speed_per_s < max_still_speed_per_s

let frame_stalled m =
  match (read_flow m left_id, read_flow m right_id) with
  | Some l, Some r ->
      is_still l && is_still r
      && Float.max l.response r.response >= peak_response
  | Some f, None | None, Some f -> is_still f && f.response >= peak_response
  | None, None -> false

let update t ~t_ms m =
  if not (frame_stalled m) then ({ since_ms = None }, Moving)
  else
    match t.since_ms with
    | None -> ({ since_ms = Some t_ms }, Moving)
    | Some s ->
        let held = int_of_float (t_ms -. s) in
        if held >= stall_ms then (t, Stalled held) else (t, Moving)

type t = { since_ms : float option }
type verdict = Moving | Stalled of int

let stall_ms = 4000
let left_id = "sv.visual_stall.left"
let right_id = "sv.visual_stall.right"

(* Two lower-ground bands (x=12%..38% and 62%..88%, y=58%..88%) avoiding the
   centred player sprite and the bottom-right minimap. *)
let left_box : Wire.box = { x = 0.12; y = 0.58; w = 0.26; h = 0.30 }
let right_box : Wire.box = { x = 0.62; y = 0.58; w = 0.26; h = 0.24 }
let flow_scale = 0.33
let min_response = 0.35

(* Below 0.015 picture widths/s with confident correlation means the ground
   is not moving under the player (smooth sunlit grass runs ~0.043/s). *)
let max_still_speed = 0.015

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
      Wire.motion_flow_probe ~scale:flow_scale ~id:left_id
        ~box:(sub_box picture left_box) ~delivery:Every ();
      Wire.motion_flow_probe ~scale:flow_scale ~id:right_id
        ~box:(sub_box picture right_box)
        ~delivery:Every ();
    ]

let create () = { since_ms = None }

let read_flow (m : Effects.measurements) id =
  match List.assoc_opt id m.probes with
  | Some (Wire.Motion_flow mf) when mf.dt_ms > 0. -> Some mf
  | _ -> None

let is_still (mf : Wire.Motion_flow.t) =
  mf.response >= min_response && mf.speed < max_still_speed

let frame_stalled m =
  match (read_flow m left_id, read_flow m right_id) with
  | Some l, Some r -> is_still l && is_still r
  | Some f, None | None, Some f -> is_still f
  | None, None -> false

let update t ~t_ms m =
  if not (frame_stalled m) then ({ since_ms = None }, Moving)
  else
    match t.since_ms with
    | None -> ({ since_ms = Some t_ms }, Moving)
    | Some s ->
        let held = int_of_float (t_ms -. s) in
        if held >= stall_ms then (t, Stalled held) else (t, Moving)

module G = Keyframe_gate

type waypoint = {
  image : string;
  min_inliers : int;
  scale : G.window option;
  from_ms : int;
  until_ms : int;
  heading_deg : float * float;
  tolerance_deg : float;
  hold_until_next : bool;
}

type t = { waypoints : waypoint list; reaim : bool; reaim_at_start : bool }
type correction = { waypoint : int; heading_deg : float; off_deg : float }

let max_waypoints = 6

let bad (w : waypoint) =
  w.until_ms < w.from_ms || w.min_inliers < 0 || w.tolerance_deg < 0.
  || match w.scale with Some s -> s.low > s.high | None -> false

let check t =
  let n = List.length t.waypoints in
  if n < 1 || n > max_waypoints then Error "needs 1 to 6 waypoints"
  else if List.exists bad t.waypoints then
    Error
      "a waypoint's window ends before it starts, or its min_inliers, \
       tolerance or scale window is off"
  else Ok t

let references t =
  List.map
    (fun (w : waypoint) : G.reference ->
      {
        image = w.image;
        min_inliers = w.min_inliers;
        scale = w.scale;
        yaw_deg = None;
      })
    t.waypoints

type turned = from_ms:float -> to_ms:float -> float

let wanted_deg (w : waypoint) ~(turned : turned) ~at_ms =
  let a, b = w.heading_deg in
  let from = float_of_int w.from_ms and until = float_of_int w.until_ms in
  let span = until -. from in
  let f = if span <= 0. then 0. else (at_ms -. from) /. span in
  let clamped = Float.min until (Float.max from at_ms) in
  a
  +. ((b -. a) *. Float.min 1. (Float.max 0. f))
  +. turned ~from_ms:clamped ~to_ms:at_ms

let within (w : waypoint) ~at_ms =
  at_ms >= float_of_int w.from_ms && at_ms <= float_of_int w.until_ms

(* A waypoint steers in its window, and past it while no later one has held
   when it holds on. *)
let active (w : waypoint) i ~reached ~at_ms =
  within w ~at_ms
  || (w.hold_until_next && at_ms > float_of_int w.until_ms && reached <= i)

let holds (w : waypoint) (h : G.hit) =
  h.inliers >= w.min_inliers
  &&
  match w.scale with
  | Some s -> h.scale >= s.low && h.scale <= s.high
  | None -> true

let correction i w ~turned ~at_ms h =
  let heading_deg = G.yaw_deg h in
  {
    waypoint = i;
    heading_deg;
    off_deg = heading_deg -. wanted_deg w ~turned ~at_ms;
  }

(* The latest active waypoint that holds: a later one passes an earlier one
   still in view. *)
let read t ~reached ~turned ~at_ms hits =
  let steers i w h = active w i ~reached ~at_ms && holds w h in
  let rec latest i best = function
    | w :: ws, h :: hs when steers i w h ->
        latest (i + 1) (Some (correction i w ~turned ~at_ms h)) (ws, hs)
    | _ :: ws, _ :: hs -> latest (i + 1) best (ws, hs)
    | _ -> best
  in
  latest 0 None (t.waypoints, hits)

let read_waypoint t i ~turned ~at_ms hits =
  match (List.nth_opt t.waypoints i, List.nth_opt hits i) with
  | Some w, Some h when holds w h -> Some (correction i w ~turned ~at_ms h)
  | _ -> None

let turn_deg t c =
  match List.nth_opt t.waypoints c.waypoint with
  | Some w when Float.abs c.off_deg > w.tolerance_deg -> Some (-.c.off_deg)
  | _ -> None

(* A reading comes up to a second after the frame it was taken on: a tap
   answered again on a reading from before it swings the heading both ways.
   One tap, then a reading taken after it; half the error; nothing within 5
   degrees; 15 at most. *)
let reading_lag_ms = 1000.
let gain = 0.5
let deadband_deg = 5.
let max_turn_deg = 15.

let steer_deg t c =
  match turn_deg t c with
  | Some d when Float.abs c.off_deg > deadband_deg ->
      Some (Float.max (-.max_turn_deg) (Float.min max_turn_deg (gain *. d)))
  | _ -> None

let probe_gate (gate : G.t option) steer =
  match (gate, steer) with
  | None, None -> None
  | Some g, None -> Some g
  | None, Some s -> Some { G.references = references s; frames = 1 }
  | Some g, Some s -> Some { g with references = g.references @ references s }

let gate_hits (gate : G.t option) hits =
  match gate with
  | None -> []
  | Some g -> List.filteri (fun i _ -> i < List.length g.references) hits

let steer_hits (gate : G.t option) hits =
  let n = match gate with None -> 0 | Some g -> List.length g.references in
  List.filteri (fun i _ -> i >= n) hits

let distance (w : waypoint) ~at_ms =
  if within w ~at_ms then 0.
  else
    Float.min
      (Float.abs (at_ms -. float_of_int w.from_ms))
      (Float.abs (at_ms -. float_of_int w.until_ms))

let nearest t ~at_ms =
  let _, best, _ =
    List.fold_left
      (fun (i, best, d) w ->
        let dw = distance w ~at_ms in
        if dw <= d then (i + 1, i, dw) else (i + 1, best, d))
      (0, 0, Float.infinity) t.waypoints
  in
  best

let min_tap_ms = 40
let max_tap_ms = 450

let tap_ms ~rate_deg_per_ms deg =
  let ms =
    int_of_float (Float.round (Camera_turn.hold_ms ~rate_deg_per_ms deg))
  in
  max min_tap_ms (min max_tap_ms ms)

let off_text t c =
  let image =
    match List.nth_opt t.waypoints c.waypoint with
    | Some w -> w.image
    | None -> "?"
  in
  Printf.sprintf "%s reads %.1f deg, %.1f deg %s of the wanted heading" image
    c.heading_deg (Float.abs c.off_deg)
    (if c.off_deg > 0. then "right" else "left")

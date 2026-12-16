type window = { low : float; high : float }

type reference = {
  image : string;
  min_inliers : int;
  scale : window option;
  yaw_deg : window option;
}

type t = { references : reference list; frames : int }
type hit = { inliers : int; dx : float; dy : float; scale : float; rot : float }

(* The focal length measured on Area Zero frames: 367 px at 640 wide. *)
let focal_px = 367.
let study_width_px = 640.
let focal_widths = focal_px /. study_width_px
let half_turn_deg = 180.
let degrees_per_radian = half_turn_deg /. Float.pi
let yaw_deg h = atan (h.dx /. focal_widths) *. degrees_per_radian
let max_references = 8

let within w v =
  match w with None -> true | Some w -> v >= w.low && v <= w.high

let reference_holds (r : reference) h =
  h.inliers >= r.min_inliers && within r.scale h.scale
  && within r.yaw_deg (yaw_deg h)

let holds t hits =
  List.length hits = List.length t.references
  && List.for_all2 reference_holds t.references hits

let window_ok = function None -> true | Some w -> w.low <= w.high

let check t =
  let n = List.length t.references in
  if n < 1 || n > max_references then Error "needs 1 to 8 references"
  else if t.frames < 1 then Error "frames must be 1 or more"
  else if List.exists (fun (r : reference) -> r.min_inliers < 0) t.references
  then Error "min_inliers must be 0 or more"
  else if
    List.exists
      (fun (r : reference) -> not (window_ok r.scale && window_ok r.yaw_deg))
      t.references
  then Error "a window's low end is above its high end"
  else Ok t

type streak = { count : int; last : hit list option }

let no_streak = { count = 0; last = None }

let step t s hits =
  if s.last = Some hits then s
  else { count = (if holds t hits then s.count + 1 else 0); last = Some hits }

let reached t s = s.count >= t.frames

let hit_text h =
  Printf.sprintf "%d inliers, scale %.2f, yaw %.1f deg" h.inliers h.scale
    (yaw_deg h)

let hits_text hits = String.concat "; " (List.map hit_text hits)

let window_text name = function
  | None -> ""
  | Some w -> Printf.sprintf " %s %g..%g" name w.low w.high

let reference_text (r : reference) =
  Printf.sprintf "%s (>= %d inliers%s%s)" r.image r.min_inliers
    (window_text "scale" r.scale)
    (window_text "yaw" r.yaw_deg)

let to_string t =
  Printf.sprintf "keyframe %s on %d frames"
    (String.concat ", " (List.map reference_text t.references))
    t.frames

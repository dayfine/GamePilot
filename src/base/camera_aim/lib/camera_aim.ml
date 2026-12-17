type box = { x : int; y : int; w : int; h : int }

type matcher =
  | Colour_mse of { max_score : float }
  | Grey_ncc of { min_score : float; scales : float list }
  | Colour_reader

let is_landmark matcher score =
  match matcher with
  | Colour_mse { max_score } -> score <= max_score
  | Grey_ncc { min_score; _ } -> score >= min_score
  | Colour_reader -> score > 0.

let scales = function
  | Colour_mse _ | Colour_reader -> [ 1. ]
  | Grey_ncc { scales; _ } -> scales

type landmark = {
  template : string;
  area : box;
  target_x : int;
  tolerance_px : int;
  matcher : matcher;
}

type tap_rate = {
  ms_per_hundred_px : int;
  min_tap_ms : int;
  max_tap_ms : int;
  min_tap_px : int;
  right_moves_scene_left : bool;
}

type sighting = { scale : float; left_px : int; width_px : int; score : float }

let better matcher a b =
  match matcher with
  | Colour_mse _ -> b.score < a.score
  | Grey_ncc _ | Colour_reader -> b.score > a.score

let keep_better matcher best s =
  match best with Some b when not (better matcher b s) -> best | _ -> Some s

let best matcher sightings = List.fold_left (keep_better matcher) None sightings

(* The centre stays put: the scale-1.0 template is [width_px / scale] wide,
   rounded first so 115 / 1.15 is 100, not a hair over. *)
let aim_x s =
  if s.scale = 1. then s.left_px
  else
    let width = float_of_int s.width_px in
    let base = Float.round (width /. s.scale) in
    s.left_px + int_of_float (Float.round ((width -. base) /. 2.))

type game_steps = {
  read_sightings : unit -> sighting list;
  turn : x:float -> hold_ms:int -> unit;
  log : string -> unit;
}

type error =
  | Not_seen of { score : float option }
  | Not_aimed of { x : int; taps : int }

let max_taps = 10
let hundred_px = 100

let error_code = function
  | Not_seen _ -> "landmark_not_seen"
  | Not_aimed _ -> "camera_not_aimed"

let needs = function
  | Colour_mse { max_score } -> Printf.sprintf "at most %.4f" max_score
  | Grey_ncc { min_score; _ } -> Printf.sprintf "at least %.4f" min_score
  | Colour_reader -> "read by its colours"

let error_detail landmark = function
  | Not_seen { score = None } -> landmark.template ^ " is not on screen"
  | Not_seen { score = Some score } ->
      Printf.sprintf "%s is not on screen (best score %.4f, %s)"
        landmark.template score (needs landmark.matcher)
  | Not_aimed { x; taps } ->
      Printf.sprintf "%s at %d after %d taps (target %d)" landmark.template x
        taps landmark.target_x

let check_tolerance rate landmark =
  if 2 * landmark.tolerance_px >= rate.min_tap_px then Ok ()
  else
    Error
      (Printf.sprintf
         "tolerance_px %d is under half the shortest tap's %d px: the aim \
          would bounce across the target."
         landmark.tolerance_px rate.min_tap_px)

let tap_ms rate offset_px =
  let ms = abs offset_px * rate.ms_per_hundred_px / hundred_px in
  max rate.min_tap_ms (min rate.max_tap_ms ms)

(* A landmark right of its target needs the scene moved left. *)
let tap steps rate landmark x =
  let offset = x - landmark.target_x in
  let scene_left = offset > 0 in
  let right = scene_left = rate.right_moves_scene_left in
  let hold_ms = tap_ms rate offset in
  steps.log
    (Printf.sprintf "%s at %d (target %d): camera %s %d ms." landmark.template x
       landmark.target_x
       (if right then "right" else "left")
       hold_ms);
  steps.turn ~x:(if right then 1. else -1.) ~hold_ms

let scale_note s =
  if s.scale = 1. then "" else Printf.sprintf " at scale %g" s.scale

let rec loop steps rate landmark taps =
  match best landmark.matcher (steps.read_sightings ()) with
  | None -> Error (Not_seen { score = None })
  | Some { score; _ } when not (is_landmark landmark.matcher score) ->
      Error (Not_seen { score = Some score })
  | Some s when abs (aim_x s - landmark.target_x) <= landmark.tolerance_px ->
      steps.log
        (Printf.sprintf "Camera aimed: %s%s at %d (target %d)."
           landmark.template (scale_note s) (aim_x s) landmark.target_x);
      Ok ()
  | Some s when taps >= max_taps -> Error (Not_aimed { x = aim_x s; taps })
  | Some s ->
      tap steps rate landmark (aim_x s);
      loop steps rate landmark (taps + 1)

let align steps rate landmark = loop steps rate landmark 0

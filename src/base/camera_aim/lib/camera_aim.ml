type box = { x : int; y : int; w : int; h : int }

type matcher =
  | Colour_mse of { max_score : float }
  | Grey_ncc of { min_score : float }

let is_landmark matcher score =
  match matcher with
  | Colour_mse { max_score } -> score <= max_score
  | Grey_ncc { min_score } -> score >= min_score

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

type sighting = { left_px : int; score : float }

type game_steps = {
  read_sighting : unit -> sighting option;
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
  | Grey_ncc { min_score } -> Printf.sprintf "at least %.4f" min_score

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

let rec loop steps rate landmark taps =
  match steps.read_sighting () with
  | None -> Error (Not_seen { score = None })
  | Some { score; _ } when not (is_landmark landmark.matcher score) ->
      Error (Not_seen { score = Some score })
  | Some { left_px = x; _ }
    when abs (x - landmark.target_x) <= landmark.tolerance_px ->
      steps.log
        (Printf.sprintf "Camera aimed: %s at %d (target %d)." landmark.template
           x landmark.target_x);
      Ok ()
  | Some { left_px = x; _ } when taps >= max_taps ->
      Error (Not_aimed { x; taps })
  | Some { left_px = x; _ } ->
      tap steps rate landmark x;
      loop steps rate landmark (taps + 1)

let align steps rate landmark = loop steps rate landmark 0

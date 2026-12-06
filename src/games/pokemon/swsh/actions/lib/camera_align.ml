module Failure = Engine_run.Failure

type game_steps = {
  read_left_px : unit -> int option;
  turn : x:float -> hold_ms:int -> unit;
  log : string -> unit;
}

let max_taps = 10

(* Measured on 02.01: 50 ms of full tilt moved the clock 122 px. Aim a little
   short so a tap does not overshoot; the next tap closes the rest. *)
let ms_per_hundred_px = 35
let hundred_px = 100
let min_tap_ms = 30
let max_tap_ms = 250

let tap_ms offset_px =
  let ms = abs offset_px * ms_per_hundred_px / hundred_px in
  max min_tap_ms (min max_tap_ms ms)

let not_seen = Failure.cause "landmark_not_seen" "the landmark is not on screen"

let not_aimed ~target_x x taps =
  Failure.cause "camera_not_aimed"
    (Printf.sprintf "landmark at %d after %d taps (target %d)" x taps target_x)

(* Turning right moves the scene left. *)
let tap steps ~target_x x =
  let offset = x - target_x in
  let right = offset > 0 in
  let hold_ms = tap_ms offset in
  steps.log
    (Printf.sprintf "Landmark at %d (target %d): camera %s %d ms." x target_x
       (if right then "right" else "left")
       hold_ms);
  steps.turn ~x:(if right then 1. else -1.) ~hold_ms

let rec loop steps ~target_x ~tolerance_px taps =
  match steps.read_left_px () with
  | None -> Error not_seen
  | Some x when abs (x - target_x) <= tolerance_px ->
      steps.log
        (Printf.sprintf "Camera aimed: landmark at %d (target %d)." x target_x);
      Ok ()
  | Some x when taps >= max_taps -> Error (not_aimed ~target_x x taps)
  | Some x ->
      tap steps ~target_x x;
      loop steps ~target_x ~tolerance_px (taps + 1)

let align steps ~target_x ~tolerance_px = loop steps ~target_x ~tolerance_px 0

module Failure = Engine_run.Failure

type game_steps = {
  find : unit -> float option;
  turn_camera : x:float -> hold_ms:int -> (unit, Failure.cause) result;
  walk_ahead : int -> (bool, Failure.cause) result;
  battle_started : unit -> bool;
  log : string -> unit;
}

let center = 0.5
let centered = 0.08
let ms_per_screen = 1500.
let min_tap_ms = 60
let max_tap_ms = 400

let camera_tap_ms ~off_center =
  let ms = int_of_float (Float.abs off_center *. ms_per_screen) in
  max min_tap_ms (min max_tap_ms ms)

let search_tap_ms = 300
let max_search_taps = 12
let walk_step_ms = 700
let max_steps = 40

(* One step's move, from where the target stands: not seen, the camera taps
   right to look for it; off centre, it taps toward it; centred, the player
   walks straight ahead a short way. *)
type move = Look | Turn of float | Ahead

let move_of = function
  | None -> Look
  | Some x when Float.abs (x -. center) > centered -> Turn (x -. center)
  | Some _ -> Ahead

let log_seen steps x verb =
  steps.log (Printf.sprintf "SwSh walk at Onix: at %.2f, %s." x verb)

let not_reached () =
  Error
    (Failure.cause "target_not_reached"
       (Printf.sprintf "no battle after %d steps" max_steps))

let ( let* ) = Result.bind

let rec step steps ~searches ~left =
  if steps.battle_started () then (
    steps.log "SwSh walk at Onix: battle started.";
    Ok ())
  else if left <= 0 then not_reached ()
  else
    let seen = steps.find () in
    match move_of seen with
    | Look -> look_step steps ~searches ~left
    | Turn off_center -> turn_step steps seen off_center ~searches ~left
    | Ahead -> walk_step steps seen ~searches ~left

and look_step steps ~searches ~left =
  if searches >= max_search_taps then
    Error (Failure.cause "target_not_seen" "the Onix is not on screen")
  else (
    steps.log "SwSh walk at Onix: not seen, looking right.";
    let* () = steps.turn_camera ~x:1. ~hold_ms:search_tap_ms in
    step steps ~searches:(searches + 1) ~left:(left - 1))

and turn_step steps seen off_center ~searches ~left =
  Option.iter (fun x -> log_seen steps x "turning") seen;
  let* () =
    steps.turn_camera
      ~x:(Float.copy_sign 1. off_center)
      ~hold_ms:(camera_tap_ms ~off_center)
  in
  step steps ~searches ~left:(left - 1)

and walk_step steps seen ~searches ~left =
  Option.iter (fun x -> log_seen steps x "walking") seen;
  let* left_overworld = steps.walk_ahead walk_step_ms in
  if left_overworld then (
    steps.log "SwSh walk at Onix: the screen left the overworld.";
    Ok ())
  else step steps ~searches ~left:(left - 1)

let run steps = step steps ~searches:0 ~left:max_steps

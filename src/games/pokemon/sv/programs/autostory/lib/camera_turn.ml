module Failure = Engine_run.Failure

type game_steps = {
  read_north : unit -> float option;
  submit : Sv_actions.Story_input.submit;
  unlock_minimap : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let full_turn = 2. *. Float.pi
let degrees_per_turn = 360.

(* The N sits clockwise of the minimap's top by as much as the camera faces
   anticlockwise of north. *)
let north_angle_of_heading heading_deg =
  let n = Float.rem (degrees_per_turn -. heading_deg) degrees_per_turn in
  let n = if n < 0. then n +. degrees_per_turn else n in
  n /. degrees_per_turn *. full_turn

let heading_of_north_angle n =
  let h =
    Float.rem (full_turn -. n) full_turn /. full_turn *. degrees_per_turn
  in
  if h >= degrees_per_turn then h -. degrees_per_turn
  else if h < 0. then h +. degrees_per_turn
  else h

let gap ~current ~target =
  let d = Float.rem target full_turn -. current in
  if d > Float.pi then d -. full_turn
  else if d <= -.Float.pi then d +. full_turn
  else d

(* Within 0.1 rad of north. *)
let north_margin = 0.1
let pointing_north d = d < north_margin || d > full_turn -. north_margin

type push = {
  scale : float;  (** ms per radian *)
  magnitude : float;  (** the first push's tilt *)
}

let max_pushes = 20
let max_unread = 5
let close_enough = 0.0105
let near = 0.05
let fine = { scale = 320.; magnitude = 0.5 }
let coarse = { scale = 640.; magnitude = 1. }
let min_push_ms = 64.
let min_magnitude = 0.117
let release_ms = 800
let probe_push_ms = 800
let probe_release_ms = 160

let unread =
  Failure.cause "direction_unread"
    "SV camera turn: the minimap's N did not read. Reload the save made at the \
     checkpoint's start and run it again."

let log steps line = steps.log ("SV camera turn: " ^ line)

let rec read_north_retry steps left =
  match steps.read_north () with
  | Some d -> Some d
  | None when left > 1 -> read_north_retry steps (left - 1)
  | None -> None

let definitely_locked steps =
  Sv_actions.Story_input.right_stick steps.submit (-1., 0.)
    ~hold_ms:probe_push_ms ~release_ms:probe_release_ms;
  match read_north_retry steps max_unread with
  | Some d -> pointing_north d
  | None -> false

let push_once steps ~push ~n d =
  let push =
    if Float.abs d < near then
      { fine with scale = Float.min push.scale fine.scale }
    else push
  in
  let hold_ms =
    int_of_float (Float.max (Float.abs d *. push.scale) min_push_ms)
  in
  let magnitude =
    Float.max (push.magnitude /. float_of_int (n + 1)) min_magnitude
  in
  let x = if d > 0. then -.magnitude else magnitude in
  Sv_actions.Story_input.right_stick steps.submit (x, 0.) ~hold_ms ~release_ms;
  push

(* The N hides under an objective marker that sits in the target's direction
   (the Academy's, seen from its flypoint). A camera whose N vanishes right
   after a push toward the target has arrived there; a camera whose N never
   read is nudged once, clockwise, so the N comes out from under the marker. *)
let nudge_ms = 400

let hidden_north steps ~last ~nudged =
  match last with
  | Some _ ->
      log steps "the N is hidden (an objective marker?) at the target; done.";
      `Arrived
  | None when not nudged ->
      log steps "the N is hidden (an objective marker?); nudging the camera.";
      Sv_actions.Story_input.right_stick steps.submit (-1., 0.)
        ~hold_ms:nudge_ms ~release_ms:probe_release_ms;
      `Nudged
  | _ -> `Unread

let rec turn steps target ~push ~n ~unlocked ~last ~nudged =
  if n >= max_pushes then (
    log steps (Printf.sprintf "%d pushes; stopping where it is." max_pushes);
    Ok ())
  else
    match read_north_retry steps max_unread with
    | None -> (
        match hidden_north steps ~last ~nudged with
        | `Arrived -> Ok ()
        | `Nudged -> turn steps target ~push ~n ~unlocked ~last ~nudged:true
        | `Unread -> Error unread)
    | Some current when (not unlocked) && pointing_north current ->
        unlock_if_locked steps target ~push
    | Some current -> turn_from steps target ~push ~n current

and turn_from steps target ~push ~n current =
  let d = gap ~current ~target in
  log steps
    (Printf.sprintf "at %.1f deg, target %.1f deg, gap %.1f deg."
       (heading_of_north_angle current)
       (heading_of_north_angle target)
       (-.d /. full_turn *. degrees_per_turn));
  if Float.abs d < close_enough then Ok ()
  else
    let push = push_once steps ~push ~n d in
    turn steps target ~push ~n:(n + 1) ~unlocked:true ~last:(Some current)
      ~nudged:true

and unlock_if_locked steps target ~push =
  log steps "pointing north: the minimap may be locked.";
  let result =
    if definitely_locked steps then (
      log steps "minimap locked: unlocking it.";
      steps.unlock_minimap ())
    else Ok ()
  in
  Result.bind result (fun () ->
      turn steps target ~push ~n:0 ~unlocked:true ~last:None ~nudged:false)

let face steps ~heading_deg =
  turn steps
    (north_angle_of_heading heading_deg)
    ~push:coarse ~n:0 ~unlocked:false ~last:None ~nudged:false

let recenter_hold_ms = 160
let recenter_release_ms = 800

let recenter steps =
  steps.log "recenter: L.";
  steps.submit
    [
      Wire.press ~hold_ms:recenter_hold_ms ~cooldown_ms:recenter_release_ms
        [ Wire.L ];
    ]

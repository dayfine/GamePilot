module Failure = Engine_run.Failure

type game_steps = {
  read_bearing : unit -> float option;
  submit : Story_input.submit;
  unlock_minimap : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let full_turn = 2. *. Float.pi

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

let definitely_locked steps =
  Story_input.right_stick steps.submit (-1., 0.) ~hold_ms:probe_push_ms
    ~release_ms:probe_release_ms;
  match steps.read_bearing () with Some d -> pointing_north d | None -> false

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
  Story_input.right_stick steps.submit (x, 0.) ~hold_ms ~release_ms;
  push

let rec turn steps target ~push ~n ~unlocked =
  if n >= max_pushes then (
    log steps (Printf.sprintf "%d pushes; stopping where it is." max_pushes);
    Ok ())
  else
    match steps.read_bearing () with
    | None -> Error unread
    | Some current when (not unlocked) && pointing_north current ->
        unlock_if_locked steps target ~push
    | Some current -> turn_from steps target ~push ~n current

and turn_from steps target ~push ~n current =
  let d = gap ~current ~target in
  log steps (Printf.sprintf "at %.3f, target %.3f, gap %.3f." current target d);
  if Float.abs d < close_enough then Ok ()
  else
    let push = push_once steps ~push ~n d in
    turn steps target ~push ~n:(n + 1) ~unlocked:true

and unlock_if_locked steps target ~push =
  log steps "pointing north: the minimap may be locked.";
  let result =
    if definitely_locked steps then (
      log steps "minimap locked: unlocking it.";
      steps.unlock_minimap ())
    else Ok ()
  in
  Result.bind result (fun () -> turn steps target ~push ~n:0 ~unlocked:true)

let face steps target = turn steps target ~push:coarse ~n:0 ~unlocked:false

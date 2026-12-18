module Failure = Engine_run.Failure

type game_steps = {
  read_north : unit -> float option;
  read_north_by_map : unit -> float option;
  submit : Sv_actions.Story_input.submit;
  unlock_minimap : unit -> (unit, Failure.cause) result;
  minimap_unlocked : unit -> bool;
  record_minimap_unlocked : unit -> unit;
  log : string -> unit;
}

let full_turn = 2. *. Float.pi
let degrees_per_turn = 360.
let half_turn_deg = 180.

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

let heading_gap_deg a b =
  let d = Float.rem (Float.abs (b -. a)) degrees_per_turn in
  if d > half_turn_deg then degrees_per_turn -. d else d

(* Within 0.1 rad of north. *)
let north_margin = 0.1
let pointing_north d = d < north_margin || d > full_turn -. north_margin

type push = {
  scale : float;  (** ms per radian *)
  magnitude : float;  (** the first push's tilt *)
}

type turn_limits = {
  max_pushes : int;
  max_unread : int;
  close_enough : float;
  near : float;
}

type stick_timing = {
  min_push_ms : float;
  min_magnitude : float;
  release_ms : int;
}

type button_timing = { hold_ms : int; release_ms : int }

let turn_limits =
  { max_pushes = 20; max_unread = 5; close_enough = 0.0105; near = 0.05 }

let fine = { scale = 320.; magnitude = 0.5 }
let coarse = { scale = 640.; magnitude = 1. }

let stick_timing =
  { min_push_ms = 64.; min_magnitude = 0.117; release_ms = 800 }

let lock_probe = { hold_ms = 800; release_ms = 160 }

let unread =
  Failure.cause "direction_unread"
    "SV camera turn: the minimap's N did not read. Reload the save made at the \
     checkpoint's start and run it again."

let keep_heading_deg = 15.0

let keep_heading ~log ~prev ~heading_deg (e : Failure.cause) =
  let gap = Option.map (fun p -> (p, heading_gap_deg p heading_deg)) prev in
  match gap with
  | Some (p, d) when e.code = unread.code && d <= keep_heading_deg ->
      log
        (Printf.sprintf
           "N unread; keeping previous heading %.1f deg (%.1f deg from %.1f)." p
           d heading_deg);
      Ok ()
  | _ -> Error e

let log steps line = steps.log ("SV camera turn: " ^ line)

(* A locked minimap always shows its N straight up, and nothing but
   [unlock_minimap] clicks the stick that locks it: an N read off north proves
   it unlocked for the rest of the run. *)
let rec read_north_retry steps left =
  match steps.read_north () with
  | Some d ->
      if not (pointing_north d) then steps.record_minimap_unlocked ();
      Some d
  | None when left > 1 -> read_north_retry steps (left - 1)
  | None -> None

let definitely_locked steps =
  Sv_actions.Story_input.right_stick steps.submit (-1., 0.)
    ~hold_ms:lock_probe.hold_ms ~release_ms:lock_probe.release_ms;
  match read_north_retry steps turn_limits.max_unread with
  | Some d -> pointing_north d
  | None -> false

(* A push made: the N's angle before it, its hold and tilt, and the way it
   turns the N (+1. anticlockwise). *)
type pushed = { from : float; hold_ms : int; magnitude : float; way : float }

(* Not in the fork: a push sized by the turn the last one made, to [aim] of
   the gap, so a camera a little faster than measured still stops short, and
   held at most [max_hold_ms]. A last turn under [min_measured] rad (a read's
   jitter, or a turn the wrong way) measures nothing. *)
type sizing = { aim : float; min_measured : float; max_hold_ms : float }

let sizing = { aim = 0.9; min_measured = 0.0035; max_hold_ms = 1500. }

(* Radians per ms of hold per unit of tilt the last push turned. *)
let measured_rate ~current = function
  | Some p ->
      let turned = p.way *. gap ~current:p.from ~target:current in
      if turned < sizing.min_measured then None
      else Some (turned /. float_of_int p.hold_ms /. p.magnitude)
  | None -> None

(* The rule's tilt, eased down to the floor when even [min_push_ms] at it
   would pass [aim] of the gap; the turn taken as tilt times [rate]. *)
let sized_hold ~rate ~magnitude d =
  let wanted = sizing.aim *. Float.abs d /. rate in
  let magnitude =
    if wanted /. magnitude >= stick_timing.min_push_ms then magnitude
    else
      Float.max (wanted /. stick_timing.min_push_ms) stick_timing.min_magnitude
  in
  let hold = wanted /. magnitude in
  ( Float.min (Float.max hold stick_timing.min_push_ms) sizing.max_hold_ms,
    magnitude )

let push_once steps ~push ~n ~rate ~current d =
  let push =
    if Float.abs d < turn_limits.near then
      { fine with scale = Float.min push.scale fine.scale }
    else push
  in
  let magnitude =
    Float.max
      (push.magnitude /. float_of_int (n + 1))
      stick_timing.min_magnitude
  in
  let hold_ms, magnitude =
    match rate with
    | Some rate -> sized_hold ~rate ~magnitude d
    | None ->
        ( Float.max (Float.abs d *. push.scale) stick_timing.min_push_ms,
          magnitude )
  in
  let hold_ms = int_of_float hold_ms in
  let way = if d > 0. then 1. else -1. in
  Sv_actions.Story_input.right_stick steps.submit
    (-.way *. magnitude, 0.)
    ~hold_ms ~release_ms:stick_timing.release_ms;
  (push, { from = current; hold_ms; magnitude; way })

(* The N hides under an objective marker that sits in the target's direction
   (the Academy's, seen from its flypoint). A camera whose N vanishes right
   after a push toward the target has arrived there; a camera whose N never
   read is nudged once, clockwise, so the N comes out from under the marker.
   A wild Pokémon's icon at the ring's edge turns with the N, so a nudge
   cannot uncover it, but wild Pokémon wander: an N still hidden after the
   nudge is read again after [hidden_n.wait_ms], up to [hidden_n.waits] times. *)
type hidden_n = { nudge_ms : int; waits : int; wait_ms : int }

let hidden_n = { nudge_ms = 400; waits = 3; wait_ms = 1000 }

let hidden_north steps ~last ~hidden =
  match last with
  | Some _ ->
      log steps "the N is hidden (an objective marker?) at the target; done.";
      `Arrived
  | None when hidden = 0 ->
      log steps "the N is hidden (an objective marker?); nudging the camera.";
      Sv_actions.Story_input.right_stick steps.submit (-1., 0.)
        ~hold_ms:hidden_n.nudge_ms ~release_ms:lock_probe.release_ms;
      `Retry
  | None when hidden <= hidden_n.waits ->
      log steps "the N is still hidden (a wild Pokémon's icon?); waiting.";
      Sv_actions.Story_input.wait steps.submit hidden_n.wait_ms;
      `Retry
  | None -> `Unread

(* An N the waits do not uncover is read from the map ({!game_steps}), and
   while the radar's stays hidden the turn goes on reading it there. *)
(* The map's N is good to about 6 degrees, so a turn by it stops within 5
   degrees rather than push on and risk a wrong map read. *)
let map_close_enough_deg = 5.
let map_close_enough = map_close_enough_deg /. degrees_per_turn *. full_turn

let north_by_map steps =
  let n = steps.read_north_by_map () in
  if Option.is_some n then log steps "the N is hidden; read from the map.";
  n

(* Undo the opening nudge when neither radar retries nor the map read N, so
   the camera stays near where the turn began. *)
let undo_nudge steps =
  Sv_actions.Story_input.right_stick steps.submit (1., 0.)
    ~hold_ms:hidden_n.nudge_ms ~release_ms:lock_probe.release_ms

let rec turn steps target ~push ~n ~unlocked ~last ~hidden ~by_map =
  if n >= turn_limits.max_pushes then (
    log steps
      (Printf.sprintf "%d pushes; stopping where it is." turn_limits.max_pushes);
    Ok ())
  else
    match read_north_retry steps turn_limits.max_unread with
    | None when by_map -> map_north steps target ~push ~n ~last ~nudged:false
    | None -> unread_north steps target ~push ~n ~unlocked ~last ~hidden
    | Some current when (not unlocked) && pointing_north current ->
        unlock_if_locked steps target ~push
    | Some current ->
        turn_from steps target ~push ~n ~last ~by_map:false current

and map_north steps target ~push ~n ~last ~nudged =
  match north_by_map steps with
  | Some current -> turn_from steps target ~push ~n ~last ~by_map:true current
  | None ->
      if nudged then undo_nudge steps;
      Error unread

and unread_north steps target ~push ~n ~unlocked ~last ~hidden =
  match hidden_north steps ~last ~hidden with
  | `Arrived -> Ok ()
  | `Retry ->
      turn steps target ~push ~n ~unlocked ~last ~hidden:(hidden + 1)
        ~by_map:false
  | `Unread ->
      map_north steps target ~push ~n ~last ~nudged:(Option.is_none last)

and turn_from steps target ~push ~n ~last ~by_map current =
  let d = gap ~current ~target in
  log steps
    (Printf.sprintf "at %.1f deg, target %.1f deg, gap %.1f deg."
       (heading_of_north_angle current)
       (heading_of_north_angle target)
       (-.d /. full_turn *. degrees_per_turn));
  if Float.abs d < if by_map then map_close_enough else turn_limits.close_enough
  then Ok ()
  else
    let rate = if by_map then None else measured_rate ~current last in
    let push, pushed = push_once steps ~push ~n ~rate ~current d in
    turn steps target ~push ~n:(n + 1) ~unlocked:true ~last:(Some pushed)
      ~hidden:1 ~by_map

and unlock_if_locked steps target ~push =
  log steps "pointing north: the minimap may be locked.";
  let result =
    if definitely_locked steps then (
      log steps "minimap locked: unlocking it.";
      Result.map steps.record_minimap_unlocked (steps.unlock_minimap ()))
    else Ok ()
  in
  Result.bind result (fun () ->
      turn steps target ~push ~n:0 ~unlocked:true ~last:None ~hidden:0
        ~by_map:false)

let face steps ~heading_deg =
  turn steps
    (north_angle_of_heading heading_deg)
    ~push:coarse ~n:0
    ~unlocked:(steps.minimap_unlocked ())
    ~last:None ~hidden:0 ~by_map:false

let recenter_timing = { hold_ms = 160; release_ms = 800 }

let recenter steps =
  steps.log "recenter: L.";
  steps.submit
    [
      Wire.press ~hold_ms:recenter_timing.hold_ms
        ~cooldown_ms:recenter_timing.release_ms [ Wire.L ];
    ]

module Failure = Engine_run.Failure
module Input = Switch.Menu_input

let ( let* ) = Result.bind

type sweep = { heading_deg : float; step_ms : int; tries : int }

let no_sweep = { heading_deg = 0.; step_ms = 0; tries = 1 }

let sweep_of_args args =
  let open Json_field in
  match find "sweep" args with
  | None -> Ok no_sweep
  | Some json ->
      let where = "sweep." in
      let* obj = as_object "sweep" json in
      let* heading = int ~where "heading" obj in
      let* step_ms = int ~where "step_ms" obj in
      let+ tries = int ~where "tries" obj in
      { heading_deg = float_of_int heading; step_ms; tries }

type game_steps = {
  mash : Mash_control.game_steps;
  tilt : float -> int -> (unit, Failure.cause) result;
}

(* The pan has begun 1 s after A; X then is swallowed until it ends. *)
let pan_start_ms = 1_000
let probe_release_ms = 550

(* Before each press the player walks up against the plate: a press counts
   only touching it, and a sideways step slides the player off its round
   base. *)
let face_plate_deg = 0.
let face_plate_ms = 500
let half_turn_deg = 180.

(* A miss can leave the player against the pillar's side or the edge behind
   it, which blocks a sideways step: back off first. *)
let back_off_ms = 300

let missed =
  Error
    (Failure.cause "switch_not_pressed"
       "X opened the menu: A started no camera pan")

let pan_started (mash : Mash_control.game_steps) =
  let inp : Mash_control.screen Input.game_steps =
    { read_screen = mash.read_screen; submit = mash.submit; now = mash.now }
  in
  Input.press inp Wire.A pan_start_ms;
  Input.press inp Wire.X probe_release_ms;
  if (mash.read_screen ()).main_menu then
    Result.map (fun () -> false) (mash.close_menu ())
  else Ok true

(* Try [k] steps [k] times [step_ms], alternately toward [heading_deg] and
   away, so the tries stand at 0, +1, -1, +2, -2 ... steps from the first. *)
let step_aside steps sweep k =
  let heading =
    if k mod 2 = 1 then sweep.heading_deg
    else sweep.heading_deg +. half_turn_deg
  in
  if k = 0 then Ok ()
  else
    let* () = steps.tilt half_turn_deg back_off_ms in
    steps.tilt heading (sweep.step_ms * k)

let rec attempt steps sweep ~timeout_ms k =
  let* () = step_aside steps sweep k in
  let* () = steps.tilt face_plate_deg face_plate_ms in
  let* pan = pan_started steps.mash in
  if pan then
    Mash_control.mash_until_overworld steps.mash ~b_after_a:true ~timeout_ms
  else if k + 1 >= sweep.tries then missed
  else (
    steps.mash.log
      (Printf.sprintf "Switch not pressed; %d tries left" (sweep.tries - k - 1));
    attempt steps sweep ~timeout_ms (k + 1))

let press steps sweep ~timeout_ms = attempt steps sweep ~timeout_ms 0

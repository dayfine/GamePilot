open Plza_rules.Walk_args
module Failure = Engine_run.Failure

type game_steps = {
  submit : Wire.command -> unit;
  race : Wire.command -> (Walk_screen.t -> bool) -> Walk_screen.t option;
  read_screen : unit -> Walk_screen.t;
  log : string -> unit;
  log_detail : string -> unit;
}

let ( let* ) = Result.bind

(* The L tap that recentres the camera, and the tilt the story was recorded
   with; short releases run legs back to back. *)
let recenter_hold_ms = 100
let recenter_release_ms = 150
let face_tilt_ms = 150
let face_release_ms = 100

let recenter steps =
  steps.submit
    (Walk_inputs.button Wire.L ~hold_ms:recenter_hold_ms
       ~release_ms:recenter_release_ms)

let tilt steps ~walk_only pace ~degrees ~duration_ms ~release_ms =
  match Walk_inputs.tilt ~walk_only pace ~degrees ~duration_ms ~release_ms with
  | Ok input -> Ok (steps.submit input)
  | Error e -> Error (Failure.cause ~repeats:true "walk_stick" e)

(* Runs straight on, or at the leg's angle when steered. *)
let run steps ~walk_only ~degrees duration_ms =
  tilt steps ~walk_only Walk_inputs.Run ~degrees ~duration_ms ~release_ms:0

(* L, a tilt toward the angle, then L again: the walk goes where the camera
   looks. *)
let face steps ~walk_only degrees =
  recenter steps;
  let* () =
    tilt steps ~walk_only Walk_inputs.Walk ~degrees ~duration_ms:face_tilt_ms
      ~release_ms:face_release_ms
  in
  Ok (recenter steps)

(* A dropped facing or hold leaves the screen still. A walk into a wall reads
   still too, and plays its leg twice. *)
let play_checked steps what input =
  let* () = input () in
  if (steps.read_screen ()).screen_still then (
    steps.log
      (Printf.sprintf "[PLZA] walk: the screen stayed still after %s; once more"
         what);
    input ())
  else Ok ()

let recenter_before_steered_leg steps index leg =
  if index > 0 && leg.angle_deg <> 0.0 then recenter steps

let steer_game_steps steps ~walk_only : Stick_walk.Timed_legs.game_steps =
  {
    before_leg = recenter_before_steered_leg steps;
    hold_direction = run steps ~walk_only;
  }

(* "leg 2/5 turn 90 walk 1200 ms", as the C++ logs it. *)
let leg_label index count leg =
  Printf.sprintf "leg %d/%d turn %g" (index + 1) count leg.angle_deg
  ^ if leg.walk_ms > 0 then Printf.sprintf " walk %d ms" leg.walk_ms else ""

let face_then_walk steps ~walk_only count index leg =
  let label = leg_label index count leg in
  let* () =
    if leg.angle_deg <> 0.0 then
      play_checked steps ("the turn of " ^ label) (fun () ->
          face steps ~walk_only leg.angle_deg)
    else Ok ()
  in
  if leg.walk_ms > 0 then
    play_checked steps ("the walk of " ^ label) (fun () ->
        run steps ~walk_only ~degrees:0.0 leg.walk_ms)
  else Ok ()

let rec face_then_walk_each steps ~walk_only count index = function
  | [] -> Ok ()
  | leg :: rest ->
      let* () = face_then_walk steps ~walk_only count index leg in
      face_then_walk_each steps ~walk_only count (index + 1) rest

let play_legs steps ~walk_only move =
  match move.style with
  | Steer ->
      Stick_walk.Timed_legs.play (steer_game_steps steps ~walk_only) move.legs
  | Face_then_walk ->
      (* The read the first input is checked against. *)
      ignore (steps.read_screen ());
      face_then_walk_each steps ~walk_only (List.length move.legs) 0 move.legs

let all_but_last legs = List.filteri (fun i _ -> i < List.length legs - 1) legs
let last legs = List.nth legs (List.length legs - 1)

let play_legs_but_last_walk steps ~walk_only move =
  match (move.legs, move.style) with
  | [], _ -> Ok ()
  | legs, Steer ->
      Stick_walk.Timed_legs.play_before_last
        (steer_game_steps steps ~walk_only)
        legs
  | legs, Face_then_walk ->
      let head = all_but_last legs @ [ { (last legs) with walk_ms = 0 } ] in
      play_legs steps ~walk_only { move with legs = head }

let last_leg_command ~walk_only move duration_ms =
  let degrees =
    match (move.style, move.legs) with
    | Steer, (_ :: _ as legs) -> (last legs).angle_deg
    | _ -> 0.0
  in
  match
    Walk_inputs.tilt ~walk_only Walk_inputs.Run ~degrees ~duration_ms
      ~release_ms:0
  with
  | Ok cmd -> Ok cmd
  | Error e -> Error (Failure.cause ~repeats:true "walk_stick" e)

let hold_last_leg steps ~walk_only move slice =
  let* cmd = last_leg_command ~walk_only move slice in
  Ok (steps.submit cmd)

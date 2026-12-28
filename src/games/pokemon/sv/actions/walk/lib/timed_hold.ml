type game_steps = {
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
  face_heading : unit -> (unit, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

module Input = Sv_actions.Story_input
module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind
let walk_release_ms = 400
let half_turn_deg = 180.
let rad_per_deg = Float.pi /. half_turn_deg

let stick_tilt ~tilt stick_deg =
  let a = stick_deg *. rad_per_deg in
  (tilt *. Float.sin a, tilt *. Float.cos a)

let send_at ~by ~stick_deg submit ~hold_ms =
  if hold_ms <= 0 then ()
  else if by = Walk.Ride_dash then
    Input.dash_forward ~stick_deg submit ~hold_ms ~release_ms:walk_release_ms
  else
    Input.stick_with submit
      (stick_tilt ~tilt:1. stick_deg)
      ~hold_ms ~release_ms:walk_release_ms

let send_forward ?(by = Walk.On_foot) submit ~hold_ms =
  send_at ~by ~stick_deg:0. submit ~hold_ms

let max_resumes = 3

(* Only a hold that saw the overworld stops when it goes: a hold that starts
   indoors, with no minimap, runs to its end. *)
let overworld_lost () =
  let seen = ref false in
  fun (s : Story_walk.screen) ->
    if s.overworld then (
      seen := true;
      false)
    else !seen

let cut_after ~race ~now ~send ~hold_ms =
  let stopped = ref false in
  let lost = overworld_lost () in
  let start = now () in
  send (fun cs -> stopped := race cs ~stop:lost) ~hold_ms;
  if !stopped then Some (int_of_float (now () -. start)) else None

(* Only a mounted hold races: on foot, doors and ladders hide the map. *)
let hold_measured ~by ~race ~now ~submit ~stick_deg ~hold_ms =
  let send = send_at ~by ~stick_deg in
  if not (Walk.mounted by) then (
    send submit ~hold_ms;
    hold_ms)
  else
    match cut_after ~race ~now ~send ~hold_ms with
    | Some held_ms -> min held_ms hold_ms
    | None -> hold_ms

(* A ride's hold at [tilt], [stick_deg] clockwise of the camera's forward,
   raced as a mounted {!hold_measured}. *)
let ride_at_tilt ~tilt ~stick_deg ~race ~now ~hold_ms =
  let send submit ~hold_ms =
    if hold_ms > 0 then
      Input.stick_with submit
        (stick_tilt ~tilt stick_deg)
        ~hold_ms ~release_ms:walk_release_ms
  in
  match cut_after ~race ~now ~send ~hold_ms with
  | Some held_ms -> min held_ms hold_ms
  | None -> hold_ms

let interrupted steps =
  let message =
    Printf.sprintf
      "the hold was interrupted %d times; something stops the walk there."
      max_resumes
  in
  Error (steps.failed "leg_interrupted" message)

(* What showed when the overworld went: the hold resumes for [left] ms after
   a wild battle (turned back first) or a brief loss, else ends. *)
let rec after_cut steps ~send ~left ~resumes
    (intr : Sv_actions.Walk_interrupt.t) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when resumes >= max_resumes -> interrupted steps
  | Continue -> hold_from steps ~send ~hold_ms:left ~resumes:(resumes + 1)
  | Battle_over ->
      let* () = steps.face_heading () in
      steps.log
        (Printf.sprintf "resuming the hold after a wild battle: %d ms left."
           left);
      hold_from steps ~send ~hold_ms:left ~resumes:(resumes + 1)

and hold_from steps ~send ~hold_ms ~resumes =
  match cut_after ~race:steps.race ~now:steps.now ~send ~hold_ms with
  | None -> Ok ()
  | Some held_ms ->
      let left = hold_ms - held_ms in
      Result.bind (steps.check_interrupt ())
        (after_cut steps ~send ~left ~resumes)

let hold steps ~send ~hold_ms = hold_from steps ~send ~hold_ms ~resumes:0

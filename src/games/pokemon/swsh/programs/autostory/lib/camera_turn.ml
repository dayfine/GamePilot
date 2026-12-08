let ( let* ) = Result.bind
let settle_ms = 300

let press ~x ~hold_ms =
  match Wire.stick x 0. with
  | Error detail -> Error (Engine_run.Failure.cause "turn_camera" detail)
  | Ok right_stick ->
      Ok (Wire.press ~right_stick ~hold_ms ~cooldown_ms:settle_ms [])

(* A full turn takes about 3.9 s of the right stick held all the way. *)
let ms_per_deg = 10.8
let half_turn_deg = 180.
let full_turn_deg = 360.

let hold_ms_of_deg deg =
  Float.to_int (Float.round (Float.abs deg *. ms_per_deg))

let stick_x_toward deg = if deg > 0. then 1. else -1.

let turn ~deg =
  let deg = float_of_int deg in
  press ~x:(stick_x_toward deg) ~hold_ms:(hold_ms_of_deg deg)

(* A battle drops a turn made in its intro and leaves the camera behind the
   player as before the turn, so the whole turn is made again once it is
   cleared. *)
let rec turn_in_control (steps : Swsh_actions.Screen_walk.game_steps)
    ~clear_battle ~battles ~deg =
  let* press = turn ~deg in
  steps.submit press;
  match steps.confirm_control () with
  | Ok () -> Ok ()
  | Error cause when battles <= 0 -> Error cause
  | Error _ ->
      steps.log "SwSh turn: battle took control; clearing and turning again.";
      let* () = clear_battle () in
      turn_in_control steps ~clear_battle ~battles:(battles - 1) ~deg

let signed_deg heading_deg =
  Float.rem (heading_deg +. half_turn_deg +. full_turn_deg) full_turn_deg
  -. half_turn_deg

type turn_back = { signed_deg : float; x : float; hold_ms : int }

let back_from_heading heading_deg =
  let signed_deg = signed_deg heading_deg in
  let hold_ms = hold_ms_of_deg signed_deg in
  let x = stick_x_toward (-.signed_deg) in
  if hold_ms <= 0 then None else Some { signed_deg; x; hold_ms }

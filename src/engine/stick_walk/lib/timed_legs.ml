module Leg = Engine_rules.Stick_leg

type game_steps = {
  before_leg : int -> Leg.t -> unit;
  hold_direction :
    degrees:float -> int -> (unit, Engine_run.Failure.cause) result;
}

let ( let* ) = Result.bind

let rec play_from steps index = function
  | [] -> Ok ()
  | (leg : Leg.t) :: rest ->
      steps.before_leg index leg;
      let* () =
        if leg.walk_ms > 0 then
          steps.hold_direction ~degrees:leg.angle_deg leg.walk_ms
        else Ok ()
      in
      play_from steps (index + 1) rest

let play steps legs = play_from steps 0 legs

let play_before_last steps legs =
  match List.rev legs with
  | [] -> Ok ()
  | last :: preceding ->
      let* () = play steps (List.rev preceding) in
      Ok (steps.before_leg (List.length preceding) last)

let hold submit ?run ~degrees duration_ms =
  match Switch.Stick_tilt.tilt ?run ~degrees ~duration_ms ~release_ms:0 () with
  | Ok command -> Ok (submit command)
  | Error reason ->
      Error (Engine_run.Failure.cause ~repeats:true "walk_stick" reason)

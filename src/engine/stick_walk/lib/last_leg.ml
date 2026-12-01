type budget = Command_time | Command_and_screen_time
type 'a verdict = Ended of 'a | Spent of Last_leg_hold.t

type 'screen game_steps = {
  hold_direction : int -> (unit, Engine_run.Failure.cause) result;
  read_screen : unit -> 'screen;
  read_at_ms : 'screen -> float;
}

let hold_slice_ms = 250

let next_slice ~duration_ms hold =
  let remaining = duration_ms - Last_leg_hold.sliced_ms hold in
  if remaining > 0 then min hold_slice_ms remaining else hold_slice_ms

let unfinished budget ~duration_ms hold =
  match budget with
  | Command_time -> Last_leg_hold.sliced_ms hold < duration_ms
  | Command_and_screen_time -> Last_leg_hold.unfinished hold

let ( let* ) = Result.bind

let rec slice steps ~budget ~duration_ms ~check hold =
  if not (unfinished budget ~duration_ms hold) then Ok (Spent hold)
  else
    let duration = next_slice ~duration_ms hold in
    let* () = steps.hold_direction duration in
    let screen = steps.read_screen () in
    let hold =
      Last_leg_hold.add_slice hold duration ~read_at:(steps.read_at_ms screen)
    in
    match check screen ~held_ms:(Last_leg_hold.sliced_ms hold) with
    | Some outcome -> Ok (Ended outcome)
    | None -> slice steps ~budget ~duration_ms ~check hold

let play steps ~budget ~duration_ms ~check =
  slice steps ~budget ~duration_ms ~check (Last_leg_hold.start duration_ms)

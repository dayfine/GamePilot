type 'screen game_steps = {
  await : timeout_ms:int -> ('screen -> bool) -> 'screen option;
  press : Wire.button -> unit;
  wait : int -> unit;
  log : string -> unit;
}

let hold_ms = 80
let cooldown_ms = 220

(* The first frame on which the check holds, of those taken since the last input
   ended: on a slow computer an older one still arrives seconds after it. *)
let await_since_input read ~timeout_ms holds =
  let asked = Effects.now () in
  let answers (m : Effects.measurements) = m.t_ms >= asked && holds (read m) in
  match Effects.await ~timeout_ms answers with
  | Holds m -> Some (read m)
  | Timeout -> None

let live_game_steps ~log read =
  {
    await = await_since_input read;
    press = Switch.Switch_presses.press ~hold_ms ~cooldown_ms;
    wait = Switch.Switch_presses.wait;
    log;
  }

let read_ms = 500
let now steps = steps.await ~timeout_ms:read_ms (fun _ -> true)

type 'screen game_steps = {
  await : timeout_ms:int -> ('screen -> bool) -> 'screen option;
  press : Wire.button -> unit;
  wait : int -> unit;
  log : string -> unit;
}

let hold_ms = 80
let cooldown_ms = 220

let live_game_steps ~log read =
  {
    await =
      (fun ~timeout_ms holds ->
        match Effects.await ~timeout_ms (fun m -> holds (read m)) with
        | Holds m -> Some (read m)
        | Timeout -> None);
    press = Switch.Switch_presses.press ~hold_ms ~cooldown_ms;
    wait = Switch.Switch_presses.wait;
    log;
  }

let read_ms = 500
let now steps = steps.await ~timeout_ms:read_ms (fun _ -> true)

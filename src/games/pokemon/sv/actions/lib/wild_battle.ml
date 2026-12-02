type throw_outcome = Caught | Broke_out | Throw_timeout
type flee_outcome = Fled | Blocked | Flee_timeout

type game_steps = {
  open_status_card : unit -> (Effects.measurements, string) result;
  close_status_card : unit -> (unit, string) result;
  throw_poke_ball : unit -> throw_outcome;
  attempt_flee : unit -> flee_outcome;
  log : string -> unit;
}

type timings = {
  press_ms : int;
  menu_wait_ms : int;
  tray_wait_ms : int;
  post_throw_wait_ms : int;
  b_pulse_cooldown_ms : int;
  card_timeout_ms : int;
  throw_timeout_ms : int;
  flee_timeout_ms : int;
  dpad_cooldown_ms : int;
  run_slot : int;
}

let t =
  {
    press_ms = 120;
    menu_wait_ms = 500;
    tray_wait_ms = 900;
    post_throw_wait_ms = 3000;
    b_pulse_cooldown_ms = 1200;
    card_timeout_ms = 5000;
    throw_timeout_ms = 35000;
    flee_timeout_ms = 12000;
    dpad_cooldown_ms = 220;
    run_slot = 3;
  }

let press_cmd button ~cooldown_ms =
  Wire.press ~hold_ms:t.press_ms ~cooldown_ms [ button ]

let is_battle_menu m = Option.is_some (Sv_readers.Battle_menu.read m)

let open_status_card_live ~picture ~targets () =
  let probes = Sv_readers.Battle_status_card.probes ~picture ~targets in
  Effects.with_probes probes (fun () ->
      ignore (Effects.submit [ press_cmd Wire.Y ~cooldown_ms:t.menu_wait_ms ]);
      match
        Effects.await ~timeout_ms:t.card_timeout_ms
          Sv_readers.Battle_status_card.is_open
      with
      | Effects.Holds m -> Ok m
      | Effects.Timeout -> Error "battle Check Status card did not open after Y")

let close_status_card_live ~picture () =
  let probes = Sv_readers.Battle_menu.probes ~picture in
  Effects.with_probes probes (fun () ->
      ignore (Effects.submit [ press_cmd Wire.B ~cooldown_ms:t.menu_wait_ms ]);
      match Effects.await ~timeout_ms:t.card_timeout_ms is_battle_menu with
      | Effects.Holds _ -> Ok ()
      | Effects.Timeout ->
          Error "battle menu did not return after closing Check Status card")

let b_pulses ~duration_ms =
  let stride = t.press_ms + t.b_pulse_cooldown_ms in
  let count = max 1 (duration_ms / stride) in
  List.init count (fun _ -> press_cmd Wire.B ~cooldown_ms:t.b_pulse_cooldown_ms)

let throw_commands =
  [
    press_cmd Wire.X ~cooldown_ms:t.tray_wait_ms;
    press_cmd Wire.A ~cooldown_ms:t.post_throw_wait_ms;
  ]

let classify_throw_race = function
  | Effects.Stopped m when Sv_readers.Overworld.shown m -> Caught
  | Effects.Stopped _ -> Broke_out
  | Effects.Finished _ -> Throw_timeout

let throw_poke_ball_live ~picture () =
  let probes =
    Sv_readers.Overworld.probes ~picture
    @ Sv_readers.Battle_menu.probes ~picture
  in
  let stop m = Sv_readers.Overworld.shown m || is_battle_menu m in
  let raced =
    Effects.with_probes probes (fun () ->
        ignore (Effects.submit throw_commands);
        Effects.race (b_pulses ~duration_ms:t.throw_timeout_ms) ~stop)
  in
  classify_throw_race raced

let attempt_flee_live ~picture () =
  let probes =
    Sv_readers.Overworld.probes ~picture
    @ Sv_readers.Battle_menu.probes ~picture
  in
  let downs =
    List.init t.run_slot (fun _ ->
        press_cmd Wire.Down ~cooldown_ms:t.dpad_cooldown_ms)
  in
  Effects.with_probes probes (fun () ->
      ignore
        (Effects.submit
           (downs @ [ press_cmd Wire.A ~cooldown_ms:t.menu_wait_ms ]));
      let stop m = Sv_readers.Overworld.shown m || is_battle_menu m in
      match Effects.await ~timeout_ms:t.flee_timeout_ms stop with
      | Effects.Holds m when Sv_readers.Overworld.shown m -> Fled
      | Effects.Holds _ -> Blocked
      | Effects.Timeout -> Flee_timeout)

let live_game_steps ~picture ~targets ~log =
  {
    open_status_card = open_status_card_live ~picture ~targets;
    close_status_card = close_status_card_live ~picture;
    throw_poke_ball = throw_poke_ball_live ~picture;
    attempt_flee = attempt_flee_live ~picture;
    log;
  }

let format_scores scores =
  scores
  |> List.map (fun (name, score) -> Printf.sprintf "%s=%.3f" name score)
  |> String.concat ", "

let check_species ?min_score steps targets =
  match steps.open_status_card () with
  | Error _ as e -> e
  | Ok m -> (
      let scores = Sv_readers.Battle_status_card.scores m targets in
      let matched =
        Sv_readers.Battle_status_card.match_target ?min_score m targets
      in
      steps.log
        (Printf.sprintf "SV wild battle: species scores [%s]"
           (format_scores scores));
      match steps.close_status_card () with
      | Error _ as e -> e
      | Ok () -> Ok matched)

let default_max_balls = 10

let throw_one ~max_balls steps n =
  steps.log
    (Printf.sprintf "SV wild catch: throwing Poke Ball %d/%d" n max_balls);
  match steps.throw_poke_ball () with
  | Caught ->
      steps.log (Printf.sprintf "SV wild catch: caught on ball %d" n);
      Ok (`Caught n)
  | Broke_out ->
      steps.log "SV wild catch: broke out, retrying";
      Ok `Retry
  | Throw_timeout -> Error "timed out waiting for Poke Ball throw outcome"

let catch_with_poke_ball ?(max_balls = default_max_balls) steps =
  let rec go thrown =
    if thrown >= max_balls then
      Error (Printf.sprintf "wild Pokemon not caught within %d balls" max_balls)
    else
      match throw_one ~max_balls steps (thrown + 1) with
      | Error _ as e -> e
      | Ok (`Caught n) -> Ok n
      | Ok `Retry -> go (thrown + 1)
  in
  go 0

let default_max_flee = 5

let flee_wild ?(max_attempts = default_max_flee) steps =
  let rec go attempt =
    if attempt >= max_attempts then
      Error (Printf.sprintf "failed to flee after %d attempts" max_attempts)
    else
      match steps.attempt_flee () with
      | Fled ->
          steps.log "SV wild battle: fled cleanly";
          Ok ()
      | Blocked ->
          steps.log "SV wild battle: escape blocked, retrying";
          go (attempt + 1)
      | Flee_timeout -> Error "timed out waiting for flee outcome"
  in
  go 0

type lock_state = No_lock | Locked_uncaught | Locked_caught | In_battle
type engage_outcome = Battle_started | Missed

type game_steps = {
  check_lock : unit -> lock_state;
  engage_locked : unit -> engage_outcome;
  patrol_step : int -> bool;
  turn_past_caught : unit -> unit;
  battle : Wild_battle.game_steps;
  log : string -> unit;
}

type timings = {
  zl_hold_ms : int;
  zl_mark_timeout_ms : int;
  zr_pre_ms : int;
  zr_hold_ms : int;
  engage_timeout_ms : int;
  patrol_walk_ms : int;
  patrol_turn_ms : int;
  camera_turn_ms : int;
  cooldown_ms : int;
  turn_every : int;
}

let t =
  {
    zl_hold_ms = 900;
    zl_mark_timeout_ms = 600;
    zr_pre_ms = 350;
    zr_hold_ms = 250;
    engage_timeout_ms = 9000;
    patrol_walk_ms = 1400;
    patrol_turn_ms = 550;
    camera_turn_ms = 450;
    cooldown_ms = 200;
    turn_every = 3;
  }

let is_battle_menu m = Option.is_some (Sv_readers.Battle_menu.read m)

let lock_state_of_mark = function
  | Effects.Holds m when Sv_readers.Lock_plate.caught m = Some true ->
      Locked_caught
  | Effects.Holds _ | Effects.Timeout -> Locked_uncaught

let read_caught_mark ~picture pill =
  let probes = Sv_readers.Lock_plate.mark_probes ~picture pill in
  if probes = [] then Locked_uncaught
  else
    let stop m = Option.is_some (Sv_readers.Lock_plate.caught m) in
    let awaited =
      Effects.with_probes probes (fun () ->
          Effects.await ~timeout_ms:t.zl_mark_timeout_ms stop)
    in
    lock_state_of_mark awaited

let check_lock_live ~picture () =
  let probes =
    Sv_readers.Battle_menu.probes ~picture
    @ Sv_readers.Lock_plate.probes ~picture
  in
  let cmd =
    Wire.press ~hold_ms:t.zl_hold_ms ~cooldown_ms:t.cooldown_ms [ Wire.ZL ]
  in
  let stop m =
    is_battle_menu m || Option.is_some (Sv_readers.Lock_plate.pill m)
  in
  let raced =
    Effects.with_probes probes (fun () -> Effects.race [ cmd ] ~stop)
  in
  match raced with
  | Effects.Stopped m when is_battle_menu m -> In_battle
  | Effects.Stopped m -> (
      match Sv_readers.Lock_plate.pill m with
      | Some pill -> read_caught_mark ~picture pill
      | None -> No_lock)
  | Effects.Finished _ -> No_lock

let engage_locked_live ~picture () =
  let probes = Sv_readers.Battle_menu.probes ~picture in
  let cmds =
    [
      Wire.press ~hold_ms:t.zr_pre_ms ~cooldown_ms:0 [ Wire.ZL ];
      Wire.press ~hold_ms:t.zr_hold_ms ~cooldown_ms:t.cooldown_ms
        [ Wire.ZL; Wire.ZR ];
    ]
  in
  Effects.with_probes probes (fun () ->
      ignore (Effects.submit cmds);
      match Effects.await ~timeout_ms:t.engage_timeout_ms is_battle_menu with
      | Effects.Holds _ -> Battle_started
      | Effects.Timeout -> Missed)

let stick_opt x y = Result.to_option (Wire.stick x y)

let stick_cmd ?left ?right ~hold_ms ~cooldown_ms () =
  let left_stick = Option.bind left (fun (x, y) -> stick_opt x y) in
  let right_stick = Option.bind right (fun (x, y) -> stick_opt x y) in
  Wire.press ?left_stick ?right_stick ~hold_ms ~cooldown_ms []

let patrol_step_live ~picture step =
  let probes = Sv_readers.Battle_menu.probes ~picture in
  let cmds =
    if step mod t.turn_every = 0 then
      [
        stick_cmd ~right:(1., 0.) ~hold_ms:t.patrol_turn_ms
          ~cooldown_ms:t.cooldown_ms ();
        stick_cmd ~left:(0., 1.) ~hold_ms:t.patrol_walk_ms
          ~cooldown_ms:t.cooldown_ms ();
      ]
    else
      [
        stick_cmd ~left:(0., 1.) ~hold_ms:t.patrol_walk_ms
          ~cooldown_ms:t.cooldown_ms ();
      ]
  in
  Effects.with_probes probes (fun () ->
      match Effects.race cmds ~stop:is_battle_menu with
      | Effects.Stopped _ -> true
      | Effects.Finished _ -> false)

let turn_past_caught_live () =
  ignore
    (Effects.submit
       [
         stick_cmd ~right:(1., 0.) ~hold_ms:t.camera_turn_ms
           ~cooldown_ms:t.cooldown_ms ();
       ])

let live_game_steps ~picture ~targets ~log =
  {
    check_lock = check_lock_live ~picture;
    engage_locked = engage_locked_live ~picture;
    patrol_step = patrol_step_live ~picture;
    turn_past_caught = turn_past_caught_live;
    battle = Wild_battle.live_game_steps ~picture ~targets ~log;
    log;
  }

type hunt_config = {
  skip_caught : bool;
  min_score : float option;
  max_balls : int;
  max_encounters : int;
  max_patrol_steps : int;
}

type hunt_state = {
  remaining : Sv_readers.Battle_status_card.target list;
  caught : string list;
  encounters : int;
  patrol_steps : int;
}

let remove_target name targets =
  List.filter
    (fun (t : Sv_readers.Battle_status_card.target) -> t.name <> name)
    targets

let catch_matched cfg steps st encounters name score =
  steps.log
    (Printf.sprintf "SV wild hunt: matched %s (NCC %.3f), catching" name score);
  match
    Wild_battle.catch_with_poke_ball ~max_balls:cfg.max_balls steps.battle
  with
  | Error _ as e -> e
  | Ok _balls ->
      Ok
        {
          st with
          remaining = remove_target name st.remaining;
          caught = name :: st.caught;
          encounters;
        }

let flee_non_target steps st encounters =
  steps.log "SV wild hunt: not a target species, fleeing";
  match Wild_battle.flee_wild steps.battle with
  | Error _ as e -> e
  | Ok () -> Ok { st with encounters }

let resolve_battle cfg steps st encounters =
  match
    Wild_battle.check_species ?min_score:cfg.min_score steps.battle st.remaining
  with
  | Error _ as e -> e
  | Ok (Some (name, score)) -> catch_matched cfg steps st encounters name score
  | Ok None -> flee_non_target steps st encounters

let handle_battle cfg steps st =
  if st.encounters >= cfg.max_encounters then
    Error
      (Printf.sprintf "wild hunt reached max encounters (%d)" cfg.max_encounters)
  else resolve_battle cfg steps st (st.encounters + 1)

let run_patrol_step cfg steps st =
  let next_st = { st with patrol_steps = st.patrol_steps + 1 } in
  if steps.patrol_step next_st.patrol_steps then handle_battle cfg steps next_st
  else Ok next_st

let step_patrol cfg steps st =
  if st.patrol_steps >= cfg.max_patrol_steps then
    Error
      (Printf.sprintf "wild hunt reached max patrol steps (%d)"
         cfg.max_patrol_steps)
  else run_patrol_step cfg steps st

let step_once cfg steps st =
  match steps.check_lock () with
  | In_battle -> handle_battle cfg steps st
  | Locked_caught when cfg.skip_caught ->
      steps.log "SV wild hunt: skipping already-caught lock-on";
      steps.turn_past_caught ();
      step_patrol cfg steps st
  | Locked_uncaught | Locked_caught -> (
      match steps.engage_locked () with
      | Battle_started -> handle_battle cfg steps st
      | Missed -> step_patrol cfg steps st)
  | No_lock -> step_patrol cfg steps st

let default_max_balls = 10
let default_max_encounters = 40
let default_max_patrol_steps = 120

let hunt ?(skip_caught = true) ?min_score ?(max_balls = default_max_balls)
    ?(max_encounters = default_max_encounters)
    ?(max_patrol_steps = default_max_patrol_steps) steps targets =
  let cfg =
    { skip_caught; min_score; max_balls; max_encounters; max_patrol_steps }
  in
  let rec loop st =
    if st.remaining = [] then Ok (List.rev st.caught)
    else
      match step_once cfg steps st with
      | Error _ as e -> e
      | Ok next_st -> loop next_st
  in
  loop { remaining = targets; caught = []; encounters = 0; patrol_steps = 0 }

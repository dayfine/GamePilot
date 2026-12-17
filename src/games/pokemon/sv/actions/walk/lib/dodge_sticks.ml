module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

type stop = Battle of Timed_sticks.cut | Turn of float

type seen = Dodge_frame.seen = {
  pokemon : Sv_readers.Meadow_pokemon.sighting list;
  landmark : Camera_aim.sighting list;
  ground : Sv_readers.Ground_ahead.t option;
  marks : Sv_readers.Alert_mark.mark list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Meadow_camera.pokemon list;
  keyframe : Sv_rules.Keyframe_gate.hit list option;
}

type game_steps = {
  race :
    Wire.command list ->
    started:(float -> unit) ->
    turn:(t_ms:float -> seen -> bool) ->
    stop option;
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  reaim_after_flee :
    Camera_aim.landmark -> (unit, Engine_run.Failure.cause) result;
  reaim_keyframe :
    Sv_rules.Keyframe_steer.t ->
    turned:Sv_rules.Keyframe_steer.turned ->
    at_ms:float ->
    (unit, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

open Dodge_frame
module Taps = Walk_camera_taps

let ( let* ) = Result.bind
let max_battles = 3

(* The most a walk runs past its recording to finish its detours. *)
let max_tail_ms = 4000

(* A tail shorter than this is not worth a batch. *)
let min_tail_ms = 150

let log_turn (setup : setup) steps (state : state) (w : watch) ~left ~at_ms =
  if w.want <> state.deg then steps.log (turn_text w ~left ~at_ms);
  match (w.tap, w.steer, setup.steer) with
  | Some t, Some (c, _), Some steer ->
      steps.log
        (Printf.sprintf "keyframe steer: %s; %s, %d ms left."
           (Sv_rules.Keyframe_steer.off_text steer c)
           (Taps.text t) left)
  | Some t, _, _ ->
      steps.log (Printf.sprintf "follow: %s, %d ms left." (Taps.text t) left)
  | None, _, _ -> ()

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-gap sticks; the Pokémon there are not \
        being passed."
       max_battles)

let last_moving moves =
  List.fold_left
    (fun best (m : Walk.stick_move) ->
      if Float.hypot m.x m.y >= still then Some m else best)
    None moves

let tapped (state : state) rest =
  match state.tap with Some t -> Taps.with_tap t rest | None -> rest

let watch_from (state : state) ~start =
  {
    gap = state.gap;
    alert = state.alert;
    seen_at = start;
    want = state.deg;
    tap = None;
    ground = None;
    arrived = false;
    steer = None;
  }

(* A batch's state: when the camera stops swinging from the recording's own
   turn or the tap laid over it. *)
let batch_state (state : state) ~start recorded =
  let swing = Taps.swing_end ~at:start recorded
  and tapped = Taps.tap_end ~at:start state.tap in
  let pitched =
    match state.tap with
    | Some t when t.up <> 0. -> tapped
    | _ -> state.blind_until
  in
  {
    state with
    tap_ready_at = max state.tap_ready_at (max tapped swing);
    blind_until = max swing pitched;
  }

(* The recording is used up by the way made along the line; the run to the end
   point after it, by the clock. *)
let left_at (state : state) ~start ~hold_ms at_ms =
  let ms = at_ms -. start in
  let gone =
    if state.tail then ms else Pokemon_dodge.progress ~deg:state.deg ~ms
  in
  hold_ms - max 0 (min hold_ms (int_of_float gone))

let resumed (state : state) w ~deg ~tap =
  {
    state with
    gap = w.gap;
    alert = w.alert;
    deg;
    tap;
    steered = Option.is_some tap && Option.is_some w.steer;
    steered_on =
      (match w.steer with
      | Some (_, hits) -> Some hits
      | None -> state.steered_on);
  }

let tail_ms setup (state : state) w =
  let need = int_of_float (Pokemon_dodge.to_end_ms w.gap) in
  if need >= min_tail_ms && state.tail_left >= min_tail_ms && setup.rim = 0.
  then Some (min need state.tail_left)
  else None

let tail_text w ~ms =
  Printf.sprintf
    "Pokémon dodging: %d ms more to finish the detour (%.1f s off the line)." ms
    (Pokemon_dodge.off_line w.gap)

(* A tail is aimed at the end point from where the walk is; one that a Pokémon
   turned aside is followed by another, while the tails' time lasts. *)
let tail_state state w ~ms =
  {
    (resumed state w ~deg:(Pokemon_dodge.to_end w.gap) ~tap:None) with
    tail_left = state.tail_left - ms;
    tail = true;
  }

let on_recording setup moves =
  Pokemon_dodge.on_path ~hazards:setup.hazards ~goal_side:setup.goal_side
    (Recorded_path.of_moves ~yaw:setup.yaw moves)

(* After a battle the walk restarts from a fresh pose without the old frame's
   hazards. *)
let after_battle_line setup moves =
  Pokemon_dodge.on_path (Recorded_path.of_moves ~yaw:setup.yaw moves)

let after_battle_state setup steps moves (state : state) ~left =
  {
    state with
    gap = after_battle_line setup (Timed_sticks.last ~hold_ms:left moves);
    alert = Alert_escape.calm;
    deg = 0.;
    tap = (if setup.lanes then Some Taps.after_battle_pitch else None);
    steered = false;
    battles = state.battles + 1;
    fled_at = Some (steps.now ());
  }

let arrived setup steps ~left =
  steps.log
    (Printf.sprintf "Pokémon dodging: %s; arrived, %d ms of sticks left."
       (if Option.is_some setup.keyframe then
          "the key frames match on readings in a row"
        else "the followed landmark is beside us")
       left);
  Ok ()

(* A batch's state as it starts: [batch_state], and the recording played
   before it. *)
let started setup (state : state) ~start ~hold_ms recorded =
  let played =
    if state.tail then setup.total_ms else setup.total_ms - hold_ms
  in
  { (batch_state state ~start recorded) with played_ms = played }

(* A batch's watch, state and frame test, made once at the daemon time its
   sticks go out (the first call's), not before the race: the probes' setup
   (99.55: a key frame's uploads, 4-14 s) sends no sticks, so it must not use
   up the recording. *)
let batch_clock setup (state : state) ~hold_ms recorded rest =
  let began = ref None in
  let make start =
    let w = watch_from state ~start in
    let state = started setup state ~start ~hold_ms recorded in
    let pose_moves = if state.steered then recorded else rest in
    (start, w, state, on_frame setup w ~start ~state ~pose_moves rest)
  in
  fun start ->
    match !began with
    | Some b -> b
    | None ->
        let b = make start in
        began := Some b;
        b

let rec play_from setup steps moves ~hold_ms (state : state) =
  let recorded = Timed_sticks.last ~hold_ms moves in
  let rest = tapped state recorded in
  match presses state.deg rest with
  | [] -> Ok ()
  | batch ->
      let clock = batch_clock setup state ~hold_ms recorded rest in
      let turn ~t_ms seen =
        let _, _, _, turn = clock t_ms in
        turn ~t_ms seen
      in
      let started start = ignore (clock start) in
      let stop = steps.race batch ~started ~turn in
      let start, w, state, _ = clock (steps.now ()) in
      setup.reckoned := Some w.gap;
      after_stop setup steps moves
        ~left:(left_at state ~start ~hold_ms)
        state w stop

(* The recording ran out on a detour: its last stick held on until the walk is
   back on the line and as far along it as the recording went. *)
and finish setup steps moves (state : state) w =
  match (last_moving moves, tail_ms setup state w) with
  | Some m, Some ms ->
      steps.log (tail_text w ~ms);
      play_from setup steps
        [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
        ~hold_ms:ms (tail_state state w ~ms)
  | _ -> Ok ()

and after_stop setup steps moves ~left state w = function
  | None -> finish setup steps moves state w
  | Some (Turn at_ms) when w.arrived -> arrived setup steps ~left:(left at_ms)
  | Some (Turn at_ms) ->
      log_turn setup steps state w ~left:(left at_ms) ~at_ms;
      play_from setup steps moves ~hold_ms:(left at_ms)
        (resumed state w ~deg:w.want ~tap:w.tap)
  | Some (Battle cut) ->
      setup.streak := Sv_rules.Keyframe_gate.no_streak;
      let* intr = steps.check_interrupt () in
      after_battle setup steps moves ~left:(left cut.at_ms) state intr

(* A battle leaves the player somewhere near, facing where the Pokémon was:
   the camera is turned back by the followed landmark, and the line starts
   again there. *)
and after_battle setup steps moves ~left state (intr : Map_walk.interrupt) =
  match (intr, setup.follow, setup.steer) with
  | Battle_over, Some f, _ ->
      let* () = steps.reaim_after_flee f.landmark in
      go_on setup steps moves ~left state intr
  | Battle_over, None, Some steer when steer.reaim ->
      let at_ms = float_of_int (setup.total_ms - left) in
      let* () = steps.reaim_keyframe steer ~turned:(turned setup) ~at_ms in
      go_on setup steps moves ~left state intr
  | _ -> go_on setup steps moves ~left state intr

and go_on setup steps moves ~left state (intr : Map_walk.interrupt) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when state.battles >= max_battles ->
      Error (too_many_battles steps)
  | Continue | Battle_over ->
      steps.log
        (Printf.sprintf
           "Pokémon dodging: going on after a wild battle, %d ms left." left);
      play_from setup steps moves ~hold_ms:left
        (after_battle_state setup steps moves state ~left)

(* A walk with a key-frame end that played out without the gate holding is
   not at the place. *)
let not_reached steps gate =
  steps.failed "keyframe_not_reached"
    ("the timed sticks ran out before the key frames matched ("
    ^ Sv_rules.Keyframe_gate.to_string gate
    ^ ").")

let keyframe_reached setup steps ~require_keyframe ~keyframe_hit played =
  match (played, setup.keyframe) with
  | Ok (), Some gate ->
      let hit = Sv_rules.Keyframe_gate.reached gate !(setup.streak) in
      Option.iter (fun r -> r := hit) keyframe_hit;
      if require_keyframe && not hit then Error (not_reached steps gate)
      else Ok ()
  | _ -> played

let first_state setup moves : state =
  {
    gap = on_recording setup moves;
    alert = Alert_escape.calm;
    deg = 0.;
    battles = 0;
    tail_left = max_tail_ms;
    tail = false;
    tap = None;
    tap_ready_at = 0.;
    blind_until = 0.;
    fled_at = None;
    played_ms = 0;
    steered = false;
    steered_on = None;
  }

let run steps ?(gap = true) ?(lanes = false) ?(rim = 0.) ?follow ?arrive_x_px
    ?keyframe ?(require_keyframe = true) ?keyframe_hit ?steer
    ?(camera_yaw = Sv_rules.camera_yaw) ?(hazards = Plane_hazards.none)
    ?(goal_side = 0.) ~reckoned moves =
  let follow =
    Option.map
      (fun landmark -> Taps.{ landmark; rate = Sv_rules.camera_tap_rate })
      follow
  in
  let streak = ref Sv_rules.Keyframe_gate.no_streak in
  let setup =
    {
      avoid = gap;
      hazards;
      goal_side;
      reckoned;
      lanes;
      rim;
      follow;
      arrive_x_px;
      keyframe;
      streak;
      yaw = camera_yaw;
      steer;
      total_ms = Timed_sticks.total_ms moves;
      recording = moves;
      steer_reached = ref (-1);
    }
  in
  keyframe_reached setup steps ~require_keyframe ~keyframe_hit
    (play_from setup steps moves ~hold_ms:setup.total_ms
       (first_state setup moves))

let play steps ?gap ?lanes ?rim ?follow ?arrive_x_px ?keyframe ?steer
    ?camera_yaw moves =
  run steps ?gap ?lanes ?rim ?follow ?arrive_x_px ?keyframe ?steer ?camera_yaw
    ~reckoned:(ref None) moves

let play_reckoned steps ?gap ?keyframe ?require_keyframe ?keyframe_hit
    ?camera_yaw ?hazards ?goal_side moves =
  let reckoned = ref None in
  Result.map
    (fun () -> Option.map Pokemon_dodge.reckoned !reckoned)
    (run steps ?gap ?keyframe ?require_keyframe ?keyframe_hit ?camera_yaw
       ?hazards ?goal_side ~reckoned moves)

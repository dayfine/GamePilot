module Overworld_camera = Sv_avoid.Overworld_camera
module Ground_centering = Sv_avoid.Ground_centering
module Line_place = Sv_avoid.Line_place
module Pokemon_dodge = Sv_avoid.Pokemon_dodge
module Walk = Sv_rules.Walk_args

type stop = Battle of Timed_sticks.cut | Turn of float | Stalled of int

type seen = Dodge_frame.seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  landmark : Camera_aim.sighting list;
  ground : Sv_readers.Ground_ahead.t option;
  marks : Sv_readers.Alert_mark.mark list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Overworld_camera.pokemon list;
  keyframe : Sv_rules.Keyframe_gate.hit list option;
  corridor : Sv_readers.Corridor_surface.reading option;
  walkable_ground : Sv_readers.Walkable_ground.reading option;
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
open Stick_turns
module Taps = Walk_camera_taps

let ( let* ) = Result.bind

(* At most 3 battles; detours get up to 4 s of tail, skipping tails < 150 ms. *)
let max_battles = 3
let max_tail_ms = Sv_dodging.Stretch_progress.max_tail_ms
let min_tail_ms = 150

let log_turn (setup : setup) steps (state : state) (w : watch) ~left ~at_ms =
  if w.want <> state.deg then steps.log (turn_text w ~left ~at_ms);
  match (w.tap, w.steer, setup.steer) with
  | Some t, Some (c, _), Some s ->
      steps.log
        (Printf.sprintf "keyframe steer: %s; %s, %d ms left."
           (Sv_rules.Keyframe_steer.off_text s c)
           (Taps.text t) left)
  | Some t, _, _ ->
      steps.log (Printf.sprintf "follow: %s, %d ms left." (Taps.text t) left)
  | None, _, _ -> ()

let last_moving moves =
  List.fold_left
    (fun best (m : Walk.stick_move) ->
      if Float.hypot m.x m.y >= still then Some m else best)
    None moves

(* A batch's state as it starts: camera swing/tap windows and played ms. *)
let started setup (state : state) ~start ~hold_ms recorded =
  let swing = Taps.swing_end ~at:start recorded
  and tapped = Taps.tap_end ~at:start state.tap in
  let pitched =
    match state.tap with
    | Some t when t.up <> 0. -> tapped
    | _ -> state.blind_until
  in
  let played_ms =
    if state.tail then setup.total_ms else setup.total_ms - hold_ms
  in
  {
    state with
    tap_ready_at = max state.tap_ready_at (max tapped swing);
    blind_until = max swing pitched;
    played_ms;
  }

(* Recording uses progress along the line; tail uses wall clock. *)
let left_at (state : state) ~start ~hold_ms at_ms =
  let ms = at_ms -. start in
  let gone =
    if state.tail then ms else Line_place.progress ~deg:state.deg ~ms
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
    centre = w.centre;
    ground_center = w.ground_center;
  }

let tail_ms setup (state : state) w =
  let need = int_of_float (Line_place.to_end_ms (Pokemon_dodge.line w.gap)) in
  if need >= min_tail_ms && state.tail_left >= min_tail_ms && setup.rim = 0.
  then Some (min need state.tail_left)
  else None

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-gap sticks; the Pokémon there are not \
        being passed."
       max_battles)

let tail_state state w ~ms =
  {
    (resumed state w
       ~deg:(Line_place.to_end (Pokemon_dodge.line w.gap))
       ~tap:None)
    with
    tail_left = state.tail_left - ms;
    tail = true;
  }

let tail_msg w ~ms =
  Printf.sprintf
    "Pokémon dodging: %d ms more to finish the detour (%.1f s off the line)." ms
    (Line_place.off_line (Pokemon_dodge.line w.gap))

let on_recording moves =
  Pokemon_dodge.on_path
    (Sv_motion.Motion.line motion ~before:(0., 0.)
       { x = 0.; y = 0.; heading = 0. }
       moves)

let calm_state moves (state : state) ~left =
  let gap = on_recording (Sv_motion.Stick_moves.last ~hold_ms:left moves) in
  { state with gap; alert = Alert_escape.calm; deg = 0. }

let after_battle_state setup steps moves state ~left =
  {
    (calm_state moves state ~left) with
    tap = (if setup.lanes then Some Taps.after_battle_pitch else None);
    steered = false;
    battles = state.battles + 1;
    fled_at = Some (steps.now ());
    centre = Corridor_edges.empty_centre;
    ground_center = Ground_centering.initial;
  }

let arrived setup steps ~left =
  let why =
    if Option.is_some setup.keyframe then
      "the key frames match on readings in a row"
    else "the followed landmark is beside us"
  in
  steps.log
    (Printf.sprintf "Pokémon dodging: %s; arrived, %d ms of sticks left." why
       left);
  Ok ()

let make_batch setup (state : state) ~hold_ms recorded rest start =
  let w =
    {
      gap = state.gap;
      alert = state.alert;
      seen_at = start;
      want = state.deg;
      tap = None;
      ground = None;
      arrived = false;
      steer = None;
      centre = state.centre;
      ground_center = state.ground_center;
    }
  in
  let state = started setup state ~start ~hold_ms recorded in
  let pose_moves = if state.steered then recorded else rest in
  (start, w, state, on_frame setup w ~start ~state ~pose_moves rest)

(* Made once at daemon stick start so probe uploads do not consume sticks. *)
let batch_clock setup (state : state) ~hold_ms recorded rest =
  let began = ref None in
  fun start ->
    match !began with
    | Some b -> b
    | None ->
        let b = make_batch setup state ~hold_ms recorded rest start in
        began := Some b;
        b

let stall_error steps held_ms =
  Error
    (steps.failed "leg_stalled"
       (Printf.sprintf "walk stalled (%d ms) after 1 escape sidestep." held_ms))

let fall_error steps =
  Error
    (steps.failed "leg_fell"
       "cliff fall detected (player absent from torso anchor for ~2 s).")

let rec play_from setup steps moves ~hold_ms (state : state) =
  let recorded = Sv_motion.Stick_moves.last ~hold_ms moves in
  let rest =
    match state.tap with Some t -> Taps.with_tap t recorded | None -> recorded
  in
  match presses state.deg rest with
  | Error why -> Error (steps.failed "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok batch ->
      let clock = batch_clock setup state ~hold_ms recorded rest in
      let turn ~t_ms seen =
        let _, _, _, f = clock t_ms in
        f ~t_ms seen
      in
      let stop = steps.race batch ~started:(fun s -> ignore (clock s)) ~turn in
      let start, w, state, _ = clock (steps.now ()) in
      after_stop setup steps moves
        ~left:(left_at state ~start ~hold_ms)
        state w stop

(* Recording ran out on a detour: hold last stick until back on the line.
   A tail batch that ran to completion without interruption is already done. *)
and finish setup steps moves (state : state) w =
  if state.tail || Ground_centering.engaged w.ground_center then Ok ()
  else
    match (last_moving moves, tail_ms setup state w) with
    | Some m, Some ms ->
        steps.log (tail_msg w ~ms);
        play_from setup steps
          [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
          ~hold_ms:ms (tail_state state w ~ms)
    | _ -> Ok ()

and after_stop setup steps moves ~left state w = function
  | None -> finish setup steps moves state w
  | Some (Turn _) when Ground_centering.fell w.ground_center -> fall_error steps
  | Some (Turn at_ms) when w.arrived -> arrived setup steps ~left:(left at_ms)
  | Some (Turn at_ms) ->
      log_turn setup steps state w ~left:(left at_ms) ~at_ms;
      play_from setup steps moves ~hold_ms:(left at_ms)
        (resumed state w ~deg:w.want ~tap:w.tap)
  | Some (Stalled held_ms) -> stall_error steps held_ms
  | Some (Battle cut) ->
      setup.streak := Sv_rules.Keyframe_gate.no_streak;
      let* intr = steps.check_interrupt () in
      after_battle setup steps moves ~left:(left cut.at_ms) state intr

(* After a battle, turn the camera back and restart the line from here. *)
and after_battle setup steps moves ~left state (intr : Map_walk.interrupt) =
  let* () =
    match (intr, setup.follow, setup.steer) with
    | Battle_over, Some f, _ -> steps.reaim_after_flee f.landmark
    | Battle_over, None, Some steer when steer.reaim ->
        let at_ms = float_of_int (setup.total_ms - left) in
        steps.reaim_keyframe steer ~turned:(turned setup) ~at_ms
    | _ -> Ok ()
  in
  let resume why s =
    steps.log (Printf.sprintf "Pokémon dodging: %s, %d ms left." why left);
    play_from setup steps moves ~hold_ms:left s
  in
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | Continue ->
      resume "resuming after unheld dialog" (calm_state moves state ~left)
  | Battle_over when state.battles >= max_battles ->
      Error (too_many_battles steps)
  | Battle_over ->
      resume "going on after a wild battle"
        (after_battle_state setup steps moves state ~left)

let keyframe_reached setup steps played =
  match (played, setup.keyframe) with
  | Ok (), Some gate
    when not (Sv_rules.Keyframe_gate.reached gate !(setup.streak)) ->
      Error
        (steps.failed "keyframe_not_reached"
           ("the timed sticks ran out before the key frames matched ("
           ^ Sv_rules.Keyframe_gate.to_string gate
           ^ ")."))
  | _ -> played

let play steps ?(gap = true) ?(lanes = false) ?(rim = 0.) ?follow ?arrive_x_px
    ?keyframe ?steer moves =
  let setup =
    {
      avoid = gap;
      lanes;
      rim;
      follow =
        Option.map
          (fun landmark -> Taps.{ landmark; rate = Sv_rules.camera_tap_rate })
          follow;
      arrive_x_px;
      keyframe;
      streak = ref Sv_rules.Keyframe_gate.no_streak;
      steer;
      total_ms = Sv_motion.Stick_moves.total_ms moves;
      recording = moves;
      steer_reached = ref (-1);
    }
  in
  let init : state =
    {
      gap = on_recording moves;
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
      centre = Corridor_edges.empty_centre;
      ground_center = Ground_centering.initial;
    }
  in
  keyframe_reached setup steps
    (play_from setup steps moves ~hold_ms:setup.total_ms init)

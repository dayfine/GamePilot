module Walk = Sv_rules.Walk_args

type stop = Battle of Timed_sticks.cut | Turn of float | Stalled of int

type seen = Dodge_walk.seen = {
  looked : bool;
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  landmark : Camera_aim.sighting list;
  ground : Sv_readers.Ground_ahead.t option;
  marks : Sv_readers.Alert_mark.mark list;
  doubtful : Sv_readers.Overworld_pokemon.sighting list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Overworld_camera.pokemon list;
  keyframe : Sv_rules.Keyframe_gate.hit list option;
  corridor : Sv_readers.Corridor_surface.reading option;
  walkable_ground : Sv_readers.Walkable_ground.reading option;
  pack_width : float option;
  ground_motion : Visual_stall.bands;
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

open Dodge_walk
open Stick_turns
open Keyframe_tap
open Dodge_frame
module Taps = Walk_camera_taps
module Next = Next_sticks

let ( let* ) = Result.bind
let max_battles = 3

let log_turn (setup : setup) steps (state : state) (w : watch) ~left ~at_ms =
  if w.want <> state.deg then steps.log (turn_text setup w ~left ~at_ms);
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
let started (setup : setup) (state : state) ~start ~hold_ms recorded =
  (* A planned walk places what it sees with the camera's turn reckoned in. *)
  let swing =
    if Option.is_some setup.planned then start
    else Taps.swing_end ~at:start recorded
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
    if state.tail then ms else Pokemon_dodge.progress ~deg:state.deg ~ms
  in
  hold_ms - max 0 (min hold_ms (int_of_float gone))

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-gap sticks; the Pokémon there are not \
        being passed."
       max_battles)

let tail_msg w ~ms =
  Printf.sprintf
    "Pokémon dodging: %d ms more to finish the detour (%.1f s off the line)." ms
    (Pokemon_dodge.off_line w.gap)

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
      plan = state.plan;
      alert = state.alert;
      seen_at = start;
      want = state.deg;
      tap = None;
      ground = None;
      arrived = false;
      steer = None;
      centre = state.centre;
      ground_center = state.ground_center;
      last_ground = state.last_ground;
      wall = state.wall;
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
  let recorded = Timed_sticks.last ~hold_ms moves in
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
    match (last_moving moves, Next.tail_ms setup state w) with
    | Some m, Some ms ->
        steps.log (tail_msg w ~ms);
        play_from setup steps
          [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
          ~hold_ms:ms (Next.tail state w ~ms)
    | _ -> Ok ()

and after_stop setup steps moves ~left state w = function
  | None -> finish setup steps moves state w
  | Some (Turn _) when Next.fell setup w -> fall_error steps
  | Some (Turn at_ms) when w.arrived -> arrived setup steps ~left:(left at_ms)
  | Some (Turn at_ms) ->
      log_turn setup steps state w ~left:(left at_ms) ~at_ms;
      play_from setup steps moves ~hold_ms:(left at_ms)
        (Next.turned state w ~at_ms)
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
      resume "resuming after unheld dialog" (Next.calm setup moves state ~left)
  | Battle_over when state.battles >= max_battles ->
      Error (too_many_battles steps)
  | Battle_over ->
      resume "going on after a wild battle"
        (Next.after_battle setup moves state ~now:(steps.now ()) ~left)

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

let play steps ?(gap = true) ?planned ?(lanes = false) ?(rim = 0.) ?follow
    ?arrive_x_px ?keyframe ?steer ?(camera_yaw = Sv_rules.camera_yaw) moves =
  let setup =
    {
      avoid = gap;
      planned;
      lanes;
      rim;
      follow =
        Option.map
          (fun landmark -> Taps.{ landmark; rate = Sv_rules.camera_tap_rate })
          follow;
      arrive_x_px;
      keyframe;
      streak = ref Sv_rules.Keyframe_gate.no_streak;
      yaw = camera_yaw;
      steer;
      total_ms = Timed_sticks.total_ms moves;
      recording = moves;
      steer_reached = ref (-1);
    }
  in
  keyframe_reached setup steps
    (play_from setup steps moves ~hold_ms:setup.total_ms
       (Next.first setup moves))

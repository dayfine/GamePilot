module World = Meadow_world
module Dodge_sticks = Sv_walk.Dodge_sticks
module Walk = Sv_rules.Walk_args

type leg = {
  name : string;
  moves : Walk.stick_move list;
  steered : bool;
  follow : Meadow_follow.far option;
  keyframe : Sv_rules.Keyframe_gate.t option;
  steer : Sv_rules.Keyframe_steer.t option;
}

type battle = Meadow_run_state.battle = {
  at_ms : float;
  with_ : string;
  leg : string;
  seen_before : int;
}

type outcome = {
  battles : battle list;
  fell : string option;
  wedged_ms : float;
  friend_ms : float;
  ended : World.vec;
  turns : int;
  failure : string option;
  trace : World.vec list;
  frames_wild_near : int;
  frames_wild_near_seen : int;
  false_sightings : int;
  steering : Meadow_steering.t;
  ran_ms : float;
  metrics : Nav_metrics.t;
}

open Meadow_run_state

let frame_ms = 50.
let camera_dead_ms = World.fitted.press_dead_ms
let flee_ms = 12000.
let calm_after_flee_ms = 2000.

(* A wild Pokémon within this of the player should be in the reader's list. *)
let near_s = 3.

(* Seen before a battle: listed by the reader this long before the touch. *)
let before_ms = 5000.

let pair = function
  | Some s -> (s : Wire.stick :> float * float)
  | None -> (0., 0.)

let score_near r read (t : World.thing) =
  if World.wild t && World.distance t.at r.world.player <= near_s then (
    r.near <- r.near + 1;
    if List.exists (fun ((s : World.thing), _) -> s == t) read then
      r.near_seen <- r.near_seen + 1)

let remember r (t : World.thing) =
  if World.wild t then
    r.recent <- (t.name, r.world.t_ms) :: List.remove_assoc t.name r.recent
  else r.false_sightings <- r.false_sightings + 1

(* Lowest on screen first, as the reader lists them. *)
let nearest_first (a : Sv_readers.Meadow_pokemon.sighting)
    (b : Sv_readers.Meadow_pokemon.sighting) =
  compare (b.y +. b.h) (a.y +. a.h)

(* What the readers make of the world now, and the score of it. *)
let noisy r (t, b) =
  Option.map (fun b -> (t, b)) (Meadow_noise.blob r.world.rng r.noise b)

let strays r =
  match Meadow_noise.stray r.world.rng r.noise with
  | Some b when Sv_readers.Meadow_pokemon.is_pokemon b ->
      r.false_sightings <- r.false_sightings + 1;
      [ b ]
  | _ -> []

let look r : Dodge_sticks.seen =
  let w = r.world in
  let read =
    List.filter
      (fun (_, b) -> Sv_readers.Meadow_pokemon.is_pokemon b)
      (List.filter_map (noisy r) (Meadow_view.herd_blobs w))
  in
  List.iter (score_near r read) w.things;
  List.iter (fun (t, _) -> remember r t) read;
  {
    Meadow_view.blind with
    pokemon =
      List.sort nearest_first
        (List.map Sv_readers.Meadow_pokemon.sighting_of
           (List.map snd read @ strays r));
    landmark = Option.fold ~none:[] ~some:(Meadow_follow.sightings w) r.follow;
    marks = (if r.avoid then Meadow_view.marks w else []);
    curious = (if r.avoid && r.curious then Meadow_view.curious_marks w else []);
    rocks = Meadow_view.ground_read w ~edges:r.edges;
  }

(* The frame the walk gets: the readers' answer [lag_frames] ago, and the
   key-frame probe's latest reading, late by its own delay. *)
let lagged r =
  Queue.push (look r) r.pending;
  let seen =
    if Queue.length r.pending > r.lag_frames then Queue.pop r.pending
    else Meadow_view.blind
  in
  {
    seen with
    keyframe =
      Option.bind r.keyframe (fun p -> Meadow_keyframe.reading p r.world);
  }

(* The key-frame probe over a gate's pictures, fresh: no reading yet. *)
let hold_probe r gate =
  r.keyframe <- Option.map (Meadow_keyframe.for_gate r.pictures) gate

let seen_before r (t : World.thing) =
  match List.assoc_opt t.name r.recent with
  | Some at when r.world.t_ms -. at <= before_ms -> 1
  | _ -> 0

let battle_with r (t : World.thing) : Dodge_sticks.stop =
  let at_ms = r.world.t_ms in
  r.battles <-
    { at_ms; with_ = t.name; leg = r.leg; seen_before = seen_before r t }
    :: r.battles;
  t.calm_until <- at_ms +. flee_ms +. calm_after_flee_ms;
  t.motion <- Stand;
  Battle { at_ms; heading_deg = None }

let stopped r : Dodge_sticks.stop option =
  let w = r.world in
  if Option.is_some w.fell then
    Some (Battle { at_ms = w.t_ms; heading_deg = None })
  else Option.map (battle_with r) (World.touching w)

let rec frames r ~turn ~left ~right ms =
  if ms <= 0. then None
  else
    let dt = Float.min frame_ms ms in
    World.step r.world ~left ~right ~dt_ms:dt;
    r.steer <- Meadow_steering.passed r.steer r.world;
    match stopped r with
    | Some stop -> Some stop
    | None ->
        if turn ~t_ms:r.world.t_ms (lagged r) then
          Some (Dodge_sticks.Turn r.world.t_ms)
        else frames r ~turn ~left ~right (ms -. dt)

(* A press: the camera answers the right stick after its dead time and a short
   tap's loss, each press at a rate a little off the measured one. *)
let press r ~turn ~left ~right ms =
  if right = (0., 0.) then frames r ~turn ~left ~right ms
  else
    let w = r.world in
    let lost = ms -. Sv_rules.Camera_turn.turned_ms ms in
    let dead = Float.min (w.cam.press_dead_ms +. lost) ms in
    w.turn_gain <- 1. +. Meadow_noise.normal w.rng w.cam.tap_spread;
    match frames r ~turn ~left ~right:(0., 0.) dead with
    | Some stop -> Some stop
    | None -> frames r ~turn ~left ~right (ms -. dead)

let rec race r (cs : Wire.command list) ~turn =
  match cs with
  | [] -> None
  | Press { left_stick; right_stick; hold_ms; _ } :: rest -> (
      match
        press r ~turn ~left:(pair left_stick) ~right:(pair right_stick)
          (float_of_int hold_ms)
      with
      | Some stop -> Some stop
      | None -> race r rest ~turn)
  | Wait { wait_ms } :: rest -> (
      match
        frames r ~turn ~left:(0., 0.) ~right:(0., 0.) (float_of_int wait_ms)
      with
      | Some stop -> Some stop
      | None -> race r rest ~turn)

let failed code detail = { Engine_run.Failure.code; detail; repeats = false }

(* A fall is the warp back's dialog; a battle is fled, taking [flee_ms]. *)
let after_stop r =
  match r.world.fell with
  | Some where -> Error (failed "unexpected_dialog" ("fell over " ^ where))
  | None ->
      r.world.t_ms <- r.world.t_ms +. flee_ms;
      (* The battle faced the player at the Pokémon: some heading of its own. *)
      if r.fled_camera then
        r.world.camera <- Meadow_follow.random_heading r.world.rng;
      if r.pushed then Meadow_push.push r.world;
      Queue.clear r.pending;
      (* The readings on their way were of the battle. *)
      r.keyframe <- Option.map Meadow_keyframe.fresh r.keyframe;
      Ok Sv_walk.Map_walk.Battle_over

let steer_to r deg =
  r.steer <-
    Meadow_steering.turned r.steer ~held:r.held ~deg
      ~range:(Meadow_steering.nearest_wild r.world);
  r.held <- deg

let logged r line =
  r.dodge_log line;
  if Meadow_steering.is_turn line then r.turns <- r.turns + 1;
  Option.iter (steer_to r) (Meadow_steering.turn_of line)

(* A standing tap turns the camera from its first frame, as measured. *)
let idle r ~right ms =
  ignore (frames r ~turn:(fun ~t_ms:_ _ -> false) ~left:(0., 0.) ~right ms)

let reaim_after_flee r (landmark : Camera_aim.landmark) =
  match r.follow with
  | Some far when r.reaim ->
      Sv_walk.Flee_reaim.run
        (Meadow_follow.reaim_steps ~idle:(idle r) ~failed ~log:(logged r)
           r.world far)
        Sv_rules.camera_tap_rate landmark
  | _ -> Ok ()

(* Standing, the key-frame probe's first reading over a gate's pictures. *)
let reading_wait_ms = 3000.

let read_fresh r gate =
  hold_probe r (Some gate);
  let got = ref None in
  let (_ : Dodge_sticks.stop option) =
    frames r
      ~turn:(fun ~t_ms:_ (seen : Dodge_sticks.seen) ->
        got := seen.keyframe;
        Option.is_some seen.keyframe)
      ~left:(0., 0.) ~right:(0., 0.) reading_wait_ms
  in
  !got

let reaim_steps r steer : Sv_walk.Keyframe_reaim.game_steps =
  let stand () = idle r ~right:(0., 0.) Sv_rules.Keyframe_steer.reading_lag_ms
  and gate = Sv_rules.Keyframe_steer.probe_gate None (Some steer) in
  {
    stand_still = stand;
    read_hits = (fun () -> Option.bind gate (read_fresh r));
    turn = (fun ~x ~hold_ms -> idle r ~right:(x, 0.) (float_of_int hold_ms));
    log = logged r;
  }

(* After a battle, standing, the camera turned back onto the waypoint key
   frames as the console does; the walk's own probe held again after. *)
let reaim_keyframe r steer ~turned ~at_ms =
  let kept = r.keyframe in
  let reaimed =
    Sv_walk.Keyframe_reaim.run (reaim_steps r steer)
      ~rate_deg_per_ms:r.world.cam.turn_deg_per_ms steer ~turned ~at_ms
  in
  r.keyframe <- Option.map Meadow_keyframe.fresh kept;
  reaimed

let game_steps r : Dodge_sticks.game_steps =
  {
    race =
      (fun cs ~started ~turn ->
        started r.world.t_ms;
        race r cs ~turn);
    check_interrupt = (fun () -> after_stop r);
    reaim_after_flee = reaim_after_flee r;
    reaim_keyframe = reaim_keyframe r;
    now = (fun () -> r.world.t_ms);
    failed;
    log = logged r;
  }

let moves_at_all (l : leg) =
  List.exists
    (fun (m : Walk.stick_move) -> Float.hypot m.x m.y >= World.still)
    l.moves

let play_leg r steps (l : leg) =
  r.leg <- l.name;
  r.follow <- l.follow;
  let follow = Option.map (fun (f : Meadow_follow.far) -> f.aim) l.follow
  and camera_yaw =
    World.camera_yaw r.world ~dead_ms:r.world.cam.press_dead_ms
  in
  hold_probe r (Sv_rules.Keyframe_steer.probe_gate l.keyframe l.steer);
  Dodge_sticks.play steps ~gap:(r.avoid && l.steered) ?follow
    ?keyframe:l.keyframe ?steer:l.steer ~camera_yaw l.moves

let rec walk_legs r steps = function
  | [] -> None
  | l :: rest -> (
      match play_leg r steps l with
      | Ok () -> walk_legs r steps rest
      | Error (c : Engine_run.Failure.cause) ->
          Some (l.name ^ ": " ^ c.code ^ " " ^ c.detail))

type nonrec run = run

let start = start

let outcome r failure =
  let world = r.world in
  {
    battles = List.rev r.battles;
    fell = world.fell;
    wedged_ms = world.wedged_ms;
    friend_ms = world.friend_ms;
    ended = world.player;
    turns = r.turns;
    failure;
    trace = List.rev world.trace;
    frames_wild_near = r.near;
    frames_wild_near_seen = r.near_seen;
    false_sightings = r.false_sightings;
    steering = r.steer;
    ran_ms = world.t_ms -. (flee_ms *. float_of_int (List.length r.battles));
    metrics =
      Nav_metrics.of_samples ~start:{ x = 0.; y = 0. } (List.rev world.samples);
  }

let play world ~avoid ?lag_frames ?noise ?fled_camera ?reaim ?curious ?edges
    ?pushed ?pictures legs =
  let r =
    start world ~avoid ?lag_frames ?noise ?fled_camera ?reaim ?curious ?edges
      ?pushed ?pictures ()
  in
  outcome r (walk_legs r (game_steps r) (List.filter moves_at_all legs))

let dodge_steps = game_steps
let hold_probe = hold_probe
let wait r ms = idle r ~right:(0., 0.) ms
let read_fresh = read_fresh

let turn r ~deg =
  let hold =
    Float.round
      (Sv_rules.Camera_turn.hold_ms
         ~rate_deg_per_ms:Sv_rules.camera_yaw.standing deg)
  in
  if hold > 0. then
    ignore
      (press r
         ~turn:(fun ~t_ms:_ _ -> false)
         ~left:(0., 0.)
         ~right:(Float.copy_sign 1. deg, 0.)
         hold)

let camera_dead_ms = camera_dead_ms

let piece (l : leg) i (moves, far) =
  { l with name = Printf.sprintf "%s#%d" l.name i; moves; follow = Some far }

let followed (l : leg) =
  List.mapi (piece l)
    (Meadow_follow.stretches ~dead_ms:camera_dead_ms
       ~turn_deg_per_ms:World.fitted.turn_deg_per_ms l.moves)

module World = Meadow_world
module Berth_sticks = Sv_walk.Berth_sticks
module Walk = Sv_rules.Walk_args

type leg = { name : string; moves : Walk.stick_move list }
type battle = { at_ms : float; with_ : string; leg : string; seen_before : int }

type outcome = {
  battles : battle list;
  fell : string option;
  wedged_ms : float;
  ended : World.vec;
  turns : int;
  failure : string option;
  trace : World.vec list;
  frames_wild_near : int;
  frames_wild_near_seen : int;
  false_sightings : int;
}

type run = {
  world : World.t;
  avoid : bool;
  lag_frames : int;
  mutable leg : string;
  mutable battles : battle list;
  mutable turns : int;
  mutable near : int;
  mutable near_seen : int;
  mutable false_sightings : int;
  mutable recent : (string * float) list;
  pending : Berth_sticks.seen Queue.t;
}

let frame_ms = 50.
let camera_dead_ms = 60.
let flee_ms = 12000.
let calm_after_flee_ms = 2000.

(* A wild Pokémon within this of the player should be in the reader's list. *)
let near_s = 3.

(* A battle's Pokémon counts as seen before when the reader listed it within
   this long before the touch. *)
let before_ms = 5000.

let nothing : Berth_sticks.seen =
  { pokemon = []; landmark = []; ground = None; marks = [] }

let pair = function
  | Some s -> (s : Wire.stick :> float * float)
  | None -> (0., 0.)

(* What the readers make of the world now, and the score of it. *)
let look r : Berth_sticks.seen =
  let w = r.world in
  let read =
    List.filter
      (fun (_, b) -> Sv_readers.Meadow_pokemon.is_pokemon b)
      (World.herd_blobs w)
  in
  List.iter
    (fun (t : World.thing) ->
      if World.wild t && World.distance t.at w.player <= near_s then (
        r.near <- r.near + 1;
        if List.exists (fun ((s : World.thing), _) -> s == t) read then
          r.near_seen <- r.near_seen + 1))
    w.things;
  List.iter
    (fun ((t : World.thing), _) ->
      if World.wild t then
        r.recent <- (t.name, w.t_ms) :: List.remove_assoc t.name r.recent
      else r.false_sightings <- r.false_sightings + 1)
    read;
  {
    pokemon =
      List.map (fun (_, b) -> Sv_readers.Meadow_pokemon.sighting_of b) read
      |> List.sort (fun (a : Sv_readers.Meadow_pokemon.sighting) b ->
             compare (b.y +. b.h) (a.y +. a.h));
    landmark = [];
    ground = None;
    marks = (if r.avoid then World.marks w else []);
  }

(* The frame the walk gets: the readers' answer [lag_frames] ago. *)
let lagged r =
  Queue.push (look r) r.pending;
  if Queue.length r.pending > r.lag_frames then Queue.pop r.pending else nothing

let stopped r : Berth_sticks.stop option =
  let w = r.world in
  if Option.is_some w.fell then
    Some (Battle { at_ms = w.t_ms; heading_deg = None })
  else
    match World.touching w with
    | Some t ->
        let seen_before =
          match List.assoc_opt t.name r.recent with
          | Some at when w.t_ms -. at <= before_ms -> 1
          | _ -> 0
        in
        r.battles <-
          { at_ms = w.t_ms; with_ = t.name; leg = r.leg; seen_before }
          :: r.battles;
        t.calm_until <- w.t_ms +. flee_ms +. calm_after_flee_ms;
        t.motion <- Stand;
        Some (Battle { at_ms = w.t_ms; heading_deg = None })
    | None -> None

let rec frames r ~turn ~left ~right ms =
  if ms <= 0. then None
  else
    let dt = Float.min frame_ms ms in
    World.step r.world ~left ~right ~dt_ms:dt;
    match stopped r with
    | Some stop -> Some stop
    | None ->
        if turn ~t_ms:r.world.t_ms (lagged r) then
          Some (Berth_sticks.Turn r.world.t_ms)
        else frames r ~turn ~left ~right (ms -. dt)

(* A press: the camera answers the right stick after a short dead time. *)
let press r ~turn ~left ~right ms =
  if right = (0., 0.) then frames r ~turn ~left ~right ms
  else
    let dead = Float.min camera_dead_ms ms in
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

let is_turn line =
  let has sub =
    let n = String.length sub and m = String.length line in
    let rec at i = i + n <= m && (String.sub line i n = sub || at (i + 1)) in
    at 0
  in
  has "turning" || has "running from it"

let game_steps r : Berth_sticks.game_steps =
  {
    race = race r;
    check_interrupt =
      (fun () ->
        match r.world.fell with
        | Some where ->
            Error (failed "unexpected_dialog" ("fell over " ^ where))
        | None ->
            r.world.t_ms <- r.world.t_ms +. flee_ms;
            Queue.clear r.pending;
            Ok Sv_walk.Map_walk.Battle_over);
    now = (fun () -> r.world.t_ms);
    failed;
    log = (fun line -> if is_turn line then r.turns <- r.turns + 1);
  }

let moves_at_all (l : leg) =
  List.exists
    (fun (m : Walk.stick_move) -> Float.hypot m.x m.y >= World.still)
    l.moves

let play world ~avoid ?(lag_frames = 3) legs =
  let r =
    {
      world;
      avoid;
      lag_frames;
      leg = "";
      battles = [];
      turns = 0;
      near = 0;
      near_seen = 0;
      false_sightings = 0;
      recent = [];
      pending = Queue.create ();
    }
  in
  let steps = game_steps r in
  let rec go = function
    | [] -> None
    | l :: rest -> (
        r.leg <- l.name;
        match Berth_sticks.play steps ~berth:r.avoid l.moves with
        | Ok () -> go rest
        | Error (c : Engine_run.Failure.cause) ->
            Some (l.name ^ ": " ^ c.code ^ " " ^ c.detail))
  in
  let failure = go (List.filter moves_at_all legs) in
  {
    battles = List.rev r.battles;
    fell = world.fell;
    wedged_ms = world.wedged_ms;
    ended = world.player;
    turns = r.turns;
    failure;
    trace = List.rev world.trace;
    frames_wild_near = r.near;
    frames_wild_near_seen = r.near_seen;
    false_sightings = r.false_sightings;
  }

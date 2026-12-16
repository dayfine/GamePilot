module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

type stop = Battle of Timed_sticks.cut | Turn of float

type seen = {
  pokemon : Sv_readers.Meadow_pokemon.sighting list;
  landmark : Camera_aim.sighting list;
  ground : Sv_readers.Ground_ahead.t option;
  marks : Sv_readers.Alert_mark.mark list;
}

type game_steps = {
  race : Wire.command list -> turn:(t_ms:float -> seen -> bool) -> stop option;
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let max_battles = 3
let ms_per_s = 1000.

(* A turn is held at least this long: a sighting that flickers must not make
   the stick flutter. *)
let min_turn_ms = 300.

(* A stick this small is a pause in the recording: nothing is run at. *)
let still = 0.2

(* The most a walk runs past its recording to finish its detours. *)
let max_tail_ms = 4000

(* A tail shorter than this is not worth a batch. *)
let min_tail_ms = 150

(* A camera tap toward a followed landmark: the right stick's side and how
   long it is held. *)
type tap = { side : float; up : float; ms : int }

(* The camera held up to its top pitch, where the ground ahead is read. *)
let top_pitch_ms = 1500
let to_top_pitch = { side = 0.; up = -1.; ms = top_pitch_ms }

(* From the level camera a battle leaves, the top pitch is nearer. The walk
   runs on while the camera goes back there: standing by the Pokémon just fled
   from is a second battle. *)
let after_battle_pitch = { to_top_pitch with ms = 900 }

(* The camera keeps swinging after a tap, and the frames lag: no tap is
   judged before this long after the last one ended. *)
let tap_settle_ms = 350.

type follow = { landmark : Camera_aim.landmark; rate : Camera_aim.tap_rate }

type state = {
  berth : Wide_berth.t;
  alert : Alert_escape.t;
  deg : float;
  battles : int;
  tail_left : int;
  tail : bool;
  tap : tap option;
  tap_ready_at : float;
  blind_until : float;
  fled_at : float option;
}

type setup = { avoid : bool; lanes : bool; rim : float; follow : follow option }

(* The tap that brings the landmark to its target, when it is seen and off. *)
let tap_for (f : follow) sightings =
  let l = f.landmark in
  match Camera_aim.best l.matcher sightings with
  | Some s when Camera_aim.is_landmark l.matcher s.score ->
      let off = Camera_aim.aim_x s - l.target_x in
      if abs off <= l.tolerance_px then None
      else
        let right =
          if f.rate.right_moves_scene_left then off > 0 else off < 0
        in
        Some
          {
            side = (if right then 1. else -1.);
            up = 0.;
            ms = Camera_aim.tap_ms f.rate (abs off);
          }
  | _ -> None

(* The moves with the right stick held to [tap.side] for their first
   [tap.ms]. *)
let rec with_tap (tap : tap) = function
  | [] -> []
  | moves when tap.ms <= 0 -> moves
  | (m : Walk.stick_move) :: rest when m.hold_ms <= tap.ms ->
      { m with right_stick = (tap.side, tap.up) }
      :: with_tap { tap with ms = tap.ms - m.hold_ms } rest
  | m :: rest ->
      { m with right_stick = (tap.side, tap.up); hold_ms = tap.ms }
      :: { m with hold_ms = m.hold_ms - tap.ms }
      :: rest

let turned_move deg (m : Walk.stick_move) =
  let x, y = Wide_berth.turned deg (m.x, m.y) in
  { m with x; y }

(* The stick the recording holds [ms] into the moves. *)
let rec stick_at ~ms = function
  | [] -> (0., 0.)
  | (m : Walk.stick_move) :: rest ->
      if ms < m.hold_ms then (m.x, m.y) else stick_at ~ms:(ms - m.hold_ms) rest

let pokemon_along stick sightings =
  if Float.hypot (fst stick) (snd stick) < still then []
  else
    List.filter_map Wide_berth.ground_position sightings
    |> List.map (Wide_berth.along ~stick)

let presses deg rest =
  List.filter_map
    (fun m -> Input.stick_move_press ~release_ms:0 (turned_move deg m))
    rest

(* What a batch's frames add up to: the walk's place off its line, and the
   turn the last frame asked for. *)
type watch = {
  mutable berth : Wide_berth.t;
  mutable alert : Alert_escape.t;
  mutable seen_at : float;
  mutable want : float;
  mutable tap : tap option;
  mutable ground : Sv_readers.Ground_ahead.t option;
}

(* After a flee the Pokémon fled from stands by the player still, and comes
   again: the turn that clears the nearest one in the first frames, within
   this many seconds of running, is held as from one that shows a "!". *)
let fled_look_ms = 500.
let beside_s = 2.5

let fled_from (state : state) ~t_ms pokemon =
  match (state.fled_at, Wide_berth.nearest pokemon) with
  | Some at, Some p
    when t_ms -. at <= fled_look_ms && Float.hypot p.ahead p.side <= beside_s ->
      Wide_berth.clear_of p
  | _ -> 0.

let noticed w ~(state : state) ~t_ms ~stick (seen : seen) =
  let held = state.deg and off_line = Wide_berth.off_line w.berth in
  let alert =
    Alert_escape.noticed w.alert ~t_ms ~stick ~held ~off_line seen.marks
  in
  let deg = fled_from state ~t_ms (pokemon_along stick seen.pokemon) in
  if deg <> 0. && not (Alert_escape.fleeing alert ~t_ms) then
    Alert_escape.turned alert ~t_ms ~deg
  else alert

(* A frame of a batch sent at [start] and turned by [deg]: whether to stop it
   for another turn. *)
let on_frame setup w ~start ~(state : state) rest ~t_ms (seen : seen) =
  let deg = state.deg in
  w.berth <- Wide_berth.moved w.berth ~dt_ms:(t_ms -. w.seen_at) ~deg;
  w.seen_at <- t_ms;
  let stick = stick_at ~ms:(int_of_float (t_ms -. start)) rest in
  (match seen.ground with
  | Some _ when setup.lanes && t_ms < state.blind_until -> ()
  | Some g when setup.lanes ->
      w.ground <- Some g;
      w.want <- Ground_lanes.turn w.berth ~rim:setup.rim ~held:state.deg g
  | _ ->
      (* While the camera swings a sighting's place is not the line's. *)
      if setup.avoid && t_ms >= state.blind_until then (
        let pokemon = pokemon_along stick seen.pokemon in
        w.berth <- Wide_berth.seen w.berth pokemon;
        w.want <- Wide_berth.turn w.berth pokemon));
  w.alert <- noticed w ~state ~t_ms ~stick seen;
  w.want <- Alert_escape.turn w.alert ~t_ms ~held:deg ~want:w.want;
  (match setup.follow with
  | Some f when t_ms >= state.tap_ready_at -> w.tap <- tap_for f seen.landmark
  | _ -> ());
  let at_once = Alert_escape.fleeing w.alert ~t_ms in
  (w.want <> deg && (at_once || t_ms -. start >= min_turn_ms))
  || Option.is_some w.tap

let shares row =
  String.concat " " (List.map (Printf.sprintf "%.2f") (Array.to_list row))

let ground_text = function
  | Some (g : Sv_readers.Ground_ahead.t) ->
      Printf.sprintf " Not grass near [%s], far [%s]." (shares g.near)
        (shares g.far)
  | None -> ""

let log_turn steps (state : state) w ~left ~at_ms =
  if w.want <> state.deg then
    steps.log
      (Printf.sprintf
         "wide berth: %s %.0f deg (%.1f s off the line), %d ms left.%s"
         (if Alert_escape.fleeing w.alert ~t_ms:at_ms then
            "a Pokémon noticed us, running from it at"
          else "turning")
         w.want
         (Wide_berth.off_line w.berth)
         left (ground_text w.ground));
  Option.iter
    (fun (t : tap) ->
      steps.log
        (Printf.sprintf "follow: camera %s %d ms, %d ms left."
           (if t.up <> 0. then "to the top pitch"
            else if t.side > 0. then "right"
            else "left")
           t.ms left))
    w.tap

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-berth sticks; the Pokémon there are not \
        being passed."
       max_battles)

let last_moving moves =
  List.fold_left
    (fun best (m : Walk.stick_move) ->
      if Float.hypot m.x m.y >= still then Some m else best)
    None moves

let tapped (state : state) rest =
  match state.tap with Some t -> with_tap t rest | None -> rest

(* How long the recording itself turns the camera at the start of the moves:
   a landmark read while it swings would be answered with a tap too many. *)
let rec camera_lead_ms = function
  | (m : Walk.stick_move) :: rest when m.right_stick <> (0., 0.) ->
      m.hold_ms + camera_lead_ms rest
  | _ -> 0

let swing_end ~at moves =
  match camera_lead_ms moves with
  | 0 -> at
  | ms -> at +. float_of_int ms +. tap_settle_ms

let tap_end ~at (tap : tap option) =
  match tap with
  | Some t -> at +. float_of_int t.ms +. tap_settle_ms
  | None -> at

let rec play_from setup steps moves ~hold_ms (state : state) =
  let recorded = Timed_sticks.last ~hold_ms moves in
  let rest = tapped state recorded in
  match presses state.deg rest with
  | [] -> Ok ()
  | batch ->
      let start = steps.now () in
      let w =
        {
          berth = state.berth;
          alert = state.alert;
          seen_at = start;
          want = state.deg;
          tap = None;
          ground = None;
        }
      in
      let state =
        {
          state with
          tap_ready_at =
            max state.tap_ready_at
              (max (tap_end ~at:start state.tap) (swing_end ~at:start recorded));
          blind_until =
            max
              (swing_end ~at:start recorded)
              (match state.tap with
              | Some t when t.up <> 0. -> tap_end ~at:start state.tap
              | _ -> state.blind_until);
        }
      in
      let turn = on_frame setup w ~start ~state rest in
      (* The recording is used up by the way made along the line; the run to
         the end point after it, by the clock. *)
      let left at_ms =
        let ms = at_ms -. start in
        let gone =
          if state.tail then ms else Wide_berth.progress ~deg:state.deg ~ms
        in
        hold_ms - max 0 (min hold_ms (int_of_float gone))
      in
      after_stop setup steps moves ~left state w (steps.race batch ~turn)

(* The recording ran out on a detour: its last stick held on until the walk is
   back on the line and as far along it as the recording went. *)
and finish setup steps moves (state : state) w =
  let need = int_of_float (Wide_berth.to_end_ms w.berth) in
  match last_moving moves with
  | Some m
    when need >= min_tail_ms && state.tail_left > 0 && setup.rim = 0.
         && not state.tail ->
      let ms = min need state.tail_left in
      steps.log
        (Printf.sprintf
           "wide berth: %d ms more to finish the detour (%.1f s off the line)."
           ms
           (Wide_berth.off_line w.berth));
      play_from setup steps
        [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
        ~hold_ms:ms
        {
          state with
          berth = w.berth;
          alert = w.alert;
          deg = Wide_berth.turn w.berth [];
          tap = None;
          tail_left = 0;
          tail = true;
        }
  | _ -> Ok ()

and after_stop setup steps moves ~left state w = function
  | None -> finish setup steps moves state w
  | Some (Turn at_ms) ->
      log_turn steps state w ~left:(left at_ms) ~at_ms;
      play_from setup steps moves ~hold_ms:(left at_ms)
        {
          state with
          berth = w.berth;
          alert = w.alert;
          deg = w.want;
          tap = w.tap;
        }
  | Some (Battle cut) ->
      let* intr = steps.check_interrupt () in
      after_battle setup steps moves ~left:(left cut.at_ms) state intr

(* A battle leaves the player somewhere near: the line starts again there. *)
and after_battle setup steps moves ~left state (intr : Map_walk.interrupt) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when state.battles >= max_battles ->
      Error (too_many_battles steps)
  | Continue | Battle_over ->
      steps.log
        (Printf.sprintf "wide berth: going on after a wild battle, %d ms left."
           left);
      play_from setup steps moves ~hold_ms:left
        {
          state with
          berth = Wide_berth.start ~length:(float_of_int left /. ms_per_s);
          alert = Alert_escape.calm;
          deg = 0.;
          tap = (if setup.lanes then Some after_battle_pitch else None);
          battles = state.battles + 1;
          fled_at = Some (steps.now ());
        }

let play steps ?(berth = true) ?(lanes = false) ?(rim = 0.) ?follow moves =
  let follow =
    Option.map
      (fun landmark -> { landmark; rate = Sv_rules.camera_tap_rate })
      follow
  in
  play_from
    { avoid = berth; lanes; rim; follow }
    steps moves
    ~hold_ms:(Timed_sticks.total_ms moves)
    {
      berth =
        Wide_berth.start
          ~length:(float_of_int (Timed_sticks.total_ms moves) /. ms_per_s);
      alert = Alert_escape.calm;
      deg = 0.;
      battles = 0;
      tail_left = max_tail_ms;
      tail = false;
      tap = None;
      tap_ready_at = 0.;
      blind_until = 0.;
      fled_at = None;
    }

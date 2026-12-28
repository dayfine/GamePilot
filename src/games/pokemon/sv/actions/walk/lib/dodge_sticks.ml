module Overworld_camera = Sv_avoid.Overworld_camera
module Ground_centering = Sv_avoid.Ground_centering
module Line_place = Sv_avoid.Line_place
module Pokemon_dodge = Sv_avoid.Pokemon_dodge
module Walk = Sv_rules.Walk_args

type stop = Battle of Timed_sticks.cut | Turn of float

type seen = Dodge_frame.seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  marks : Sv_readers.Alert_mark.mark list;
  curious : Sv_readers.Curious_mark.mark list;
  rocks : Overworld_camera.pokemon list;
  walkable_ground : Sv_readers.Walkable_ground.reading option;
}

type game_steps = {
  race :
    Wire.command list ->
    started:(float -> unit) ->
    turn:(t_ms:float -> seen -> bool) ->
    stop option;
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

open Dodge_frame
open Sv_dodging.Stick_turns

let ( let* ) = Result.bind

(* At most 3 battles; detours get up to 4 s of tail, skipping tails < 150 ms. *)
let max_battles = 3
let max_tail_ms = Sv_dodging.Stretch_progress.max_tail_ms
let min_tail_ms = Sv_dodging.Stretch_progress.min_tail_ms

(* The camera keeps swinging after the stick is let go, and the frames lag. *)
let swing_settle_ms = 350.

let rec camera_lead_ms = function
  | (m : Walk.stick_move) :: rest when m.right_stick <> (0., 0.) ->
      m.hold_ms + camera_lead_ms rest
  | _ -> 0

(* When the camera stops swinging, for moves sent at [at] that start with the
   recording's own camera turn. *)
let swing_end ~at moves =
  match camera_lead_ms moves with
  | 0 -> at
  | ms -> at +. float_of_int ms +. swing_settle_ms

let log_turn steps (state : state) (w : watch) ~left ~at_ms =
  if w.want <> state.deg then steps.log (turn_text w ~left ~at_ms)

let last_moving moves =
  List.fold_left
    (fun best (m : Walk.stick_move) ->
      if Float.hypot m.x m.y >= still then Some m else best)
    None moves

(* A batch's state as it starts: no sighting is placed while the camera
   swings. *)
let started (state : state) ~start moves =
  { state with blind_until = max (swing_end ~at:start moves) state.blind_until }

(* Recording uses progress along the line; tail uses wall clock. *)
let left_at (state : state) ~start ~hold_ms at_ms =
  let ms = at_ms -. start in
  let gone =
    if state.tail then ms else Line_place.progress ~deg:state.deg ~ms
  in
  hold_ms - max 0 (min hold_ms (int_of_float gone))

let resumed (state : state) w ~deg =
  {
    state with
    gap = w.gap;
    alert = w.alert;
    deg;
    ground_center = w.ground_center;
  }

let tail_ms (state : state) w =
  let need = int_of_float (Line_place.to_end_ms (Pokemon_dodge.line w.gap)) in
  if need >= min_tail_ms && state.tail_left >= min_tail_ms then
    Some (min need state.tail_left)
  else None

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-gap sticks; the Pokémon there are not \
        being passed."
       max_battles)

let tail_state state w ~ms =
  {
    (resumed state w ~deg:(Line_place.to_end (Pokemon_dodge.line w.gap))) with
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

let after_battle_state steps moves state ~left =
  {
    (calm_state moves state ~left) with
    battles = state.battles + 1;
    fled_at = Some (steps.now ());
    ground_center = Ground_centering.initial;
  }

let make_batch (state : state) moves start =
  let w =
    {
      gap = state.gap;
      alert = state.alert;
      seen_at = start;
      want = state.deg;
      ground_center = state.ground_center;
    }
  in
  let state = started state ~start moves in
  (start, w, state, on_frame w ~start ~state moves)

(* Made once at daemon stick start so probe uploads do not consume sticks. *)
let batch_clock (state : state) moves =
  let began = ref None in
  fun start ->
    match !began with
    | Some b -> b
    | None ->
        let b = make_batch state moves start in
        began := Some b;
        b

let fall_error steps =
  Error
    (steps.failed "leg_fell"
       "cliff fall detected (player absent from torso anchor for ~2 s).")

let rec play_from steps moves ~hold_ms (state : state) =
  let rest = Sv_motion.Stick_moves.last ~hold_ms moves in
  match presses state.deg rest with
  | Error why -> Error (steps.failed "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok batch ->
      let clock = batch_clock state rest in
      let turn ~t_ms seen =
        let _, _, _, f = clock t_ms in
        f ~t_ms seen
      in
      let stop = steps.race batch ~started:(fun s -> ignore (clock s)) ~turn in
      let start, w, state, _ = clock (steps.now ()) in
      after_stop steps moves ~left:(left_at state ~start ~hold_ms) state w stop

(* Recording ran out on a detour: hold last stick until back on the line.
   A tail batch that ran to completion without interruption is already done. *)
and finish steps moves (state : state) w =
  if state.tail || Ground_centering.engaged w.ground_center then Ok ()
  else
    match (last_moving moves, tail_ms state w) with
    | Some m, Some ms ->
        steps.log (tail_msg w ~ms);
        play_from steps
          [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
          ~hold_ms:ms (tail_state state w ~ms)
    | _ -> Ok ()

and after_stop steps moves ~left state w = function
  | None -> finish steps moves state w
  | Some (Turn _) when Ground_centering.fell w.ground_center -> fall_error steps
  | Some (Turn at_ms) ->
      log_turn steps state w ~left:(left at_ms) ~at_ms;
      play_from steps moves ~hold_ms:(left at_ms) (resumed state w ~deg:w.want)
  | Some (Battle cut) ->
      let* intr = steps.check_interrupt () in
      after_battle steps moves ~left:(left cut.at_ms) state intr

(* After a battle, restart the line from here. *)
and after_battle steps moves ~left state (intr : Sv_actions.Walk_interrupt.t) =
  let resume why s =
    steps.log (Printf.sprintf "Pokémon dodging: %s, %d ms left." why left);
    play_from steps moves ~hold_ms:left s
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
        (after_battle_state steps moves state ~left)

let play steps moves =
  let init : state =
    {
      gap = on_recording moves;
      alert = Alert_escape.calm;
      deg = 0.;
      battles = 0;
      tail_left = max_tail_ms;
      tail = false;
      blind_until = 0.;
      fled_at = None;
      ground_center = Ground_centering.initial;
    }
  in
  play_from steps moves ~hold_ms:(Sv_motion.Stick_moves.total_ms moves) init

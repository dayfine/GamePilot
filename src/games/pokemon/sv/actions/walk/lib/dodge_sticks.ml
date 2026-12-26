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
    keep:(unit -> bool) option ->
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
open Dodge_batch
module Taps = Walk_camera_taps
module Next = Next_sticks
module Fail = Dodge_failures

let ( let* ) = Result.bind

let log_turn (setup : setup) steps (state : state) (w : watch) ~left ~at_ms =
  if w.want <> state.deg then
    steps.log (Dodge_frame.turn_text setup w ~left ~at_ms);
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

(* The overworld was not in the pictures for this long when the sticks ended: a
   door took the player, or a loading screen, and its line is no more. *)
let left_overworld_ms = 300.

let left_overworld (setup : setup) ~asked_at ~now =
  Option.is_some setup.planned && now -. asked_at > left_overworld_ms

let say_ways (setup : setup) steps =
  let say n = steps.log ("asked way: " ^ Next_way.text n) in
  Option.iter (fun n -> List.iter say (Next_way.news n)) setup.next_way

let tapped (state : state) recorded =
  Option.fold ~none:recorded ~some:(fun t -> Taps.with_tap t recorded) state.tap

let reaim setup steps ~left =
  match (setup.follow, setup.steer) with
  | Some f, _ -> steps.reaim_after_flee f.landmark
  | None, Some steer when steer.reaim ->
      let at_ms = float_of_int (setup.total_ms - left) in
      steps.reaim_keyframe steer ~turned:(turned setup) ~at_ms
  | None, _ -> Ok ()

let asked_after (state : state) ~cut_ms ~now ~battles : Way_source.asked =
  let sent = Sent_sticks.let_go state.sent ~at_ms:cut_ms in
  { t_ms = now; sent; battles; in_battle = false; stands_since = None }

let battle_begins (setup : setup) steps (state : state) ~cut_ms =
  let ask next =
    asked_after state ~cut_ms ~now:(steps.now ()) ~battles:state.battles
    |> Next_way.battle_begins next
  in
  Option.iter ask setup.next_way

let rec play_from setup steps moves ~hold_ms (state : state) =
  let recorded = Timed_sticks.last ~hold_ms moves in
  let rest = tapped state recorded in
  let clock = Dodge_batch.clock setup state ~hold_ms recorded rest in
  match presses state.deg rest with
  | Error why -> Error (steps.failed "stick_refused" why)
  | Ok [] ->
      (* No sticks left is the line's end, not the walk's. *)
      let _, w, state, _ = clock (steps.now ()) in
      finish setup steps moves state w
  | Ok batch ->
      let asked = nothing_asked () in
      let turn = turn_asked setup ~clock ~hold_ms asked in
      let keep = keeping setup ~clock asked in
      steps.race batch ~started:(fun s -> ignore (clock s)) ~turn ~keep
      |> after_race setup steps moves ~hold_ms ~rest ~clock asked

and after_race setup steps moves ~hold_ms ~rest ~clock asked stop =
  say_ways setup steps;
  let now = steps.now () in
  let start, w, state, _ = clock now in
  let left = left_at state ~start ~hold_ms in
  match (stop, asked.hand_over) with
  | None, _ when left_overworld setup ~asked_at:asked.at_ms ~now ->
      off_the_overworld setup steps moves ~left:(left asked.at_ms) state w
  | Some (Turn _), Some (Lost why) -> Error (steps.failed "way_lost" why)
  | Some (Turn at_ms), Some (Onto_way way) ->
      let setup, runs = Walk_stands.then_waits setup way.moves in
      let turn_due = asked.turn_due in
      Next.onto_way setup state w ~start ~at_ms ~turn_due rest runs way
      |> play_from setup steps runs ~hold_ms:setup.total_ms
  | Some (Turn at_ms), Some (Into_tail ms) ->
      Next.held_on setup state w ~start ~at_ms rest
      |> into_tail setup steps moves state w ~ms
  | _ ->
      let turned = Next.turned setup state w ~start rest in
      after_stop setup steps moves ~left ~turned state w stop

(* The sticks may end in a battle's opening or a scene's: what opened decides,
   not their end. A walk given whole may also end at a door, into a scene of any
   length. *)
and off_the_overworld setup steps moves ~left state w =
  let wait = [ Wire.Wait { wait_ms = Fail.unknown_screen_ms } ] in
  let back ~t_ms:_ _ = true in
  match steps.race wait ~started:ignore ~turn:back ~keep:None with
  | Some (Battle _ as opened) ->
      let turned ~at_ms:_ = state and left _ = left in
      after_stop setup steps moves ~left ~turned state w (Some opened)
  | None when Option.is_some setup.next_way ->
      Error (Fail.unknown_screen steps.failed)
  | None | Some (Turn _ | Stalled _) -> stand setup steps state w

(* The last stick held until back on the line. *)
and into_tail setup steps moves state w ~ms held_on =
  match last_moving moves with
  | None -> stand setup steps state w
  | Some m ->
      steps.log (tail_msg w ~ms);
      play_from setup steps
        [ { m with hold_ms = ms; right_stick = (0., 0.) } ]
        ~hold_ms:ms
        (held_on (Next.tail state w ~ms))

and stand (setup : setup) steps state w =
  match setup.stands with
  | [] when Option.is_some setup.next_way -> Error (Fail.no_way steps.failed)
  | [] -> Ok ()
  | stands ->
      let hold_ms = Timed_sticks.total_ms stands in
      let setup, state = Next.onto_stands setup state w in
      play_from { setup with total_ms = hold_ms } steps stands ~hold_ms state

(* A tail batch that ran out without interruption is already done. *)
and finish (setup : setup) steps moves (state : state) w =
  if
    state.tail || setup.standing
    || (Ground_centering.engaged w.ground_center && Option.is_none setup.planned)
  then stand setup steps state w
  else
    match Next.tail_ms setup state w ~left:0 with
    | Some ms -> into_tail setup steps moves state w ~ms Fun.id
    | None -> stand setup steps state w

and after_stop setup steps moves ~left ~turned state w = function
  | None -> finish setup steps moves state w
  | Some (Turn _) when Next.fell setup w -> Error (Fail.fell steps.failed)
  | Some (Turn at_ms) when w.arrived -> arrived setup steps ~left:(left at_ms)
  | Some (Turn at_ms) ->
      log_turn setup steps state w ~left:(left at_ms) ~at_ms;
      let next = turned ~at_ms in
      let hold_ms = Next.left_after_swap next (left at_ms) in
      play_from setup steps (Next.moves_left next moves ~hold_ms) ~hold_ms next
  | Some (Stalled held_ms) -> Error (Fail.stalled steps.failed held_ms)
  | Some (Battle cut) -> (
      setup.streak := Sv_rules.Keyframe_gate.no_streak;
      battle_begins setup steps state ~cut_ms:cut.at_ms;
      let* intr = steps.check_interrupt () in
      let left = left cut.at_ms in
      match (setup.next_way, intr) with
      | Some next, Battle_over when state.battles < Fail.battles_allowed setup
        ->
          after_flee setup next steps moves ~left state ~cut_ms:cut.at_ms
      | _ -> after_battle setup steps moves ~left state w intr)

(* Off the spot at once, by the source's way or as the walk ran before. *)
and after_flee setup next steps moves ~left state ~cut_ms =
  let now = steps.now () in
  let asked = asked_after state ~cut_ms ~now ~battles:(state.battles + 1) in
  let setup, runs =
    match Next_way.battle_over next asked with
    | Some way -> Walk_stands.then_waits setup way
    | None -> Walk_stands.after_flee setup moves ~left
  in
  steps.log "asked way: on after a wild battle.";
  play_from setup steps runs ~hold_ms:setup.total_ms
    (Next.after_flee setup runs state ~cut_ms ~now)

(* After a battle, turn the camera back and restart the line from here. *)
and after_battle setup steps moves ~left state w (intr : Map_walk.interrupt) =
  let* () = if intr = Battle_over then reaim setup steps ~left else Ok () in
  let resume why s =
    steps.log (Printf.sprintf "Pokémon dodging: %s, %d ms left." why left);
    play_from setup steps moves ~hold_ms:left s
  in
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> stand setup steps state w
  | Continue ->
      resume "resuming after unheld dialog" (Next.calm setup moves state ~left)
  | Battle_over when state.battles >= Fail.battles_allowed setup ->
      Error (Fail.too_many_battles steps.failed setup)
  | Battle_over ->
      resume "going on after a wild battle"
        (Next.after_battle setup moves state ~now:(steps.now ()) ~left)

let keyframe_reached setup steps played =
  match (played, setup.keyframe) with
  | Ok (), Some gate
    when not (Sv_rules.Keyframe_gate.reached gate !(setup.streak)) ->
      Error (Fail.keyframe_not_reached steps.failed gate)
  | _ -> played

let play steps ?(gap = true) ?planned ?source ?(lanes = false) ?(rim = 0.)
    ?follow ?arrive_x_px ?keyframe ?steer ?(camera_yaw = Sv_rules.camera_yaw)
    moves =
  let setup =
    {
      avoid = gap;
      planned;
      stands = [];
      standing = false;
      next_way = Option.map Next_way.make source;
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
  let setup, moves =
    if Option.is_some source then Walk_stands.then_waits setup moves
    else Walk_stands.runs_then_stands setup moves
  in
  keyframe_reached setup steps
    (play_from setup steps moves ~hold_ms:setup.total_ms
       (Next.first setup moves))

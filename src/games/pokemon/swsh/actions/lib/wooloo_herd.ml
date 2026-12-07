module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push
module Progress = Wooloo_progress
module Sweep = Wooloo_sweep
module Pen_end = Wooloo_pen_end
module Timing = Wooloo_timing
module Log = Wooloo_herd_log
module Track = Wooloo_track
module Search = Wooloo_search
module Failure = Engine_run.Failure

type look = {
  on_field : bool;
  wool : Flock.blob list;
  landed : int;
  player : Push.point option;
  pen : Pen_end.sight;
  mat_behind : bool;
}

type held = { moved_ms : float; stalled : bool }

type game_steps = {
  look : unit -> look;
  hold : heading_deg:float -> hold_ms:int -> (held, Failure.cause) result;
  wait : int -> unit;
  clear_screen : unit -> (unit, Failure.cause) result;
  now : unit -> float;
  log : string -> unit;
  read_board : unit -> Swsh_readers.Wooloo_board.count option;
}

type summary = {
  steps : int;
  pushes : int;
  sweeps : int;
  cleared : int;
  elapsed_ms : float;
}

open Wooloo_herd_state

type state = Wooloo_herd_state.t
type next = Going of state | Ended of (summary, Failure.cause) result

let tally steps st =
  Log.tally ~sweeps:st.sweeps ~steps:st.step ~pushes:st.pushes
    ~cleared:st.cleared
    ~elapsed_ms:(steps.now () -. st.started_ms)

let finish steps st ~reason =
  steps.log (Printf.sprintf "SwSh herd: %s after %s." reason (tally steps st));
  let elapsed_ms = steps.now () -. st.started_ms in
  let { step; pushes; sweeps; cleared; _ } = st in
  Ended (Ok { steps = step; pushes; sweeps; cleared; elapsed_ms })

let fail steps st code what =
  let detail = Printf.sprintf "%s; %s" what (tally steps st) in
  steps.log ("SwSh herd: " ^ detail);
  Ended (Error (Failure.cause code detail))

let perform steps ~heading_deg ~hold_ms ~settle_ms =
  let t0 = steps.now () in
  Result.map
    (fun held ->
      steps.wait settle_ms;
      (held, steps.now () -. t0))
    (steps.hold ~heading_deg ~hold_ms)

let log_step steps st look ~tracked ~what ~look_ms (held, took_ms) =
  let player = Option.value look.player ~default:Push.usual_player in
  let nearest = Push.nearest ~player look.wool in
  steps.log
    (Log.step ~step:st.step ~where:(Sweep.describe st.walker)
       ~in_pen:(List.length look.wool) ~landed:look.landed
       ~nearest_px:(Option.map (Push.distance ~player) nearest)
       ~tracked ~what ~look_ms ~took_ms ~moved_ms:held.moved_ms
       ~stalled:held.stalled)

(* Goals and lanes: a line each, from the first step toward one to the last. *)
let follow_lanes steps st ~current =
  let walker = if current then st.walker else { st.walker with goals = [] } in
  let timing, lines =
    Timing.follow st.timing walker ~now:(steps.now ()) ~wool:st.last_wool
  in
  List.iter steps.log lines;
  { st with timing }

let lane_ended steps st = follow_lanes steps st ~current:false

let start_sweep steps (herd : Swsh_rules.herd) st =
  if st.progress.sweeps_since_progress >= herd.max_sweeps then
    fail steps st "herd_stalled"
      (Printf.sprintf "no progress in %d sweeps" herd.max_sweeps)
  else
    let number = st.sweeps + 1 in
    let walker =
      Sweep.start ~number ~side:herd.side ~south_wall:herd.south_wall
        ~lanes:herd.lanes ~lane_ms:herd.lane_ms st.walker.position
    in
    Going
      {
        st with
        sweeps = number;
        walker;
        progress = Progress.sweep_started st.progress;
        quiet_goals = None;
        sweep_started_ms = steps.now ();
        sweep_wool = st.last_wool;
      }

let sweep_done steps herd st =
  let st = lane_ended steps st in
  steps.log
    (Sweep.sweep_line st.walker
       ~ms:(steps.now () -. st.sweep_started_ms)
       ~wool:(st.sweep_wool, st.last_wool));
  let saw_wool = st.progress.seen > 0 in
  let search, change = Search.swept st.search ~saw_wool in
  Option.iter (fun c -> steps.log (Search.change_line search c)) change;
  let st = { st with search } in
  if (not saw_wool) && (not st.pen_end.seen) && change = None then
    finish steps st ~reason:"the pen is empty"
  else start_sweep steps herd st

let on_ok f = function Ok v -> f v | Error cause -> Ended (Error cause)

let walked steps st look ~tracked ~look_ms (s : Sweep.step) ((held, _) as moved)
    =
  let walker, ended =
    Sweep.after_step st.walker s ~moved_ms:held.moved_ms ~stalled:held.stalled
  in
  log_step steps st look ~tracked ~what:(Sweep.step_text s ended) ~look_ms moved;
  let pen_end =
    Pen_end.moved st.pen_end ~heading_deg:s.heading_deg ~moved_ms:held.moved_ms
  in
  Going
    { st with walker; pen_end; progress = Progress.chase_started st.progress }

let sweep_step steps (herd : Swsh_rules.herd) st look ~tracked ~look_ms =
  match Sweep.next_step st.walker ~step_ms:herd.step_ms with
  | None -> sweep_done steps herd st
  | Some s ->
      perform steps ~heading_deg:s.heading_deg ~hold_ms:s.hold_ms ~settle_ms:0
      |> on_ok (walked steps st look ~tracked ~look_ms s)

let chase_move steps st look ~player ~tracked ~look_ms (target : Flock.blob) =
  let move = Wooloo_side.move st.walker ~player target in
  perform steps ~heading_deg:move.heading_deg ~hold_ms:move.hold_ms
    ~settle_ms:move.settle_ms
  |> on_ok (fun ((held, _) as moved) ->
         let what = Push.describe move target in
         log_step steps st look ~tracked ~what ~look_ms moved;
         Going (chased st target move ~moved_ms:held.moved_ms))

let blacklist steps st (at : Push.point) =
  steps.log (Log.ignored ~step:st.step ~at ~still:st.progress.still);
  Going { st with progress = Progress.avoid st.progress ~step:st.step at }

let aim steps st look ~player ~tracked ~look_ms (target : Flock.blob) =
  let at : Push.point = { x = target.x; y = target.y } in
  let progress = Progress.chasing (Progress.sighting st.progress at) in
  let st = { st with progress } in
  if Progress.stuck progress then blacklist steps st at
  else chase_move steps st look ~player ~tracked ~look_ms target

let quiet steps herd st look ~tracked ~look_ms =
  steps.log
    (Log.quiet ~step:st.step ~stall_steps:herd.Swsh_rules.stall_steps
       ~where:(Sweep.describe st.walker));
  let st = { st with quiet_goals = Some (List.length st.walker.goals) } in
  sweep_step steps herd st look ~tracked ~look_ms

(* A search walks to the pen's south end before it chases again. *)
let to_south_end (w : Sweep.t) =
  match w.goals with
  | { kind = Sweep.Start_row | Sweep.South_wall; _ } :: _ -> true
  | _ -> false

let decide steps herd st look ~look_ms ~tracked =
  let step = st.step + 1 in
  let walker = Sweep.settle st.walker ~mat_behind:look.mat_behind in
  let progress = Progress.expire st.progress ~step in
  let st =
    follow_lanes steps { st with step; walker; progress } ~current:true
  in
  let player = Option.value look.player ~default:Push.usual_player in
  let avoid = Progress.avoids progress in
  let to_south_end = to_south_end st.walker in
  let search, change =
    Search.looked st.search ~to_south_end
      ~wool_in_view:(Push.targets ~avoid look.wool <> [])
  in
  let st = { st with search } in
  Option.iter (fun c -> steps.log (Search.change_line search c)) change;
  let targets =
    if search.mode = Search.Searching && to_south_end then []
    else Wooloo_side.targets walker (Push.targets ~avoid look.wool)
  in
  let quiet_now = st.quiet_goals = Some (List.length walker.goals) in
  let off_lane =
    List.filter
      (fun b -> not (Wooloo_side.in_lane_ahead st.walker ~player b))
      targets
  in
  match Push.nearest ~player off_lane with
  | _ when change = Some Search.Stale -> start_sweep steps herd st
  | Some _
    when (not quiet_now)
         && progress.since_progress > herd.Swsh_rules.stall_steps ->
      quiet steps herd st look ~tracked ~look_ms
  | Some target when not quiet_now ->
      aim steps st look ~player ~tracked ~look_ms target
  | _ ->
      let progress =
        if targets = [] then progress else Progress.saw_wool progress
      in
      sweep_step steps herd { st with progress } look ~tracked ~look_ms

(* The X menu the save's or the clearing's control check opens fades out over
   the first frames, and a frame of its pastel fade is not the field: the herd
   waits that long for the field before failing. *)
let field_wait_ms = 5000.
let field_poll_ms = 250

let rec await_field steps herd st ~since =
  if (steps.look ()).on_field then start_sweep steps herd st
  else if steps.now () -. since < field_wait_ms then (
    steps.wait field_poll_ms;
    await_field steps herd st ~since)
  else fail steps st "herd_no_field" "the field did not show"

(* A trainer's challenge, a cutscene or the bales falling: clear it, as a walk
   clears battles, and sweep again; a pen whose sweep finds no wool is done. *)
let clear steps herd st =
  steps.log (Log.left_field ~step:st.step);
  match steps.clear_screen () with
  | Error cause -> Ended (Error cause)
  | Ok () ->
      let st = lane_ended steps { st with cleared = st.cleared + 1 } in
      await_field steps herd st ~since:(steps.now ())

let board_full =
  Printf.sprintf "the board reads %d/%d" Swsh_readers.Wooloo_board.pen_total
    Swsh_readers.Wooloo_board.pen_total

let read_board steps st look =
  let mat_in_view = look.pen.mat_near || look.landed > 0 in
  let search, line =
    Search.board st.search ~mat_in_view ~read:steps.read_board
  in
  Option.iter steps.log line;
  { st with search }

let observe steps herd st look ~look_ms =
  let tracked = Track.describe ~before:st.previous ~after:look.wool in
  let progress = Progress.note_look st.progress look.wool in
  let last_wool = List.length look.wool in
  let pen_end = Pen_end.note st.pen_end look.pen in
  let st = { st with progress; previous = look.wool; last_wool; pen_end } in
  let st = read_board steps st look in
  let left = Search.left st.search in
  let wool_left = match left with Some n -> n > 0 | None -> false in
  match (Pen_end.ended pen_end ~wool_left, left) with
  | Some reason, _ -> finish steps (lane_ended steps st) ~reason
  | None, Some 0 -> finish steps (lane_ended steps st) ~reason:board_full
  | None, _ -> decide steps herd st look ~look_ms ~tracked

let look_and_act steps herd st =
  let t0 = steps.now () in
  let look = steps.look () in
  let look_ms = steps.now () -. t0 in
  if look.on_field || look.pen.falling then observe steps herd st look ~look_ms
  else clear steps herd st

let step steps (herd : Swsh_rules.herd) st =
  if st.step >= herd.max_steps then
    fail steps st "herd_out_of_steps" "the pen was not emptied"
  else look_and_act steps herd st

let rec loop steps herd = function
  | Going st -> loop steps herd (step steps herd st)
  | Ended result -> result

let run steps (herd : Swsh_rules.herd) =
  let now = steps.now () in
  let st = start herd ~now in
  loop steps herd (await_field steps herd st ~since:now)

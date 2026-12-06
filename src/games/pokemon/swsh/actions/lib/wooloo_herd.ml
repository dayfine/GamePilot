module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push
module Progress = Wooloo_progress
module Sweep = Wooloo_sweep
module Track = Wooloo_track
module Failure = Engine_run.Failure

type look = {
  on_field : bool;
  wool : Flock.blob list;
  landed : int;
  player : Push.point option;
}

type held = { moved_ms : float; stalled : bool }

type game_steps = {
  look : unit -> look;
  hold : heading_deg:float -> hold_ms:int -> (held, Failure.cause) result;
  wait : int -> unit;
  clear_screen : unit -> (unit, Failure.cause) result;
  now : unit -> float;
  log : string -> unit;
}

type summary = {
  steps : int;
  pushes : int;
  sweeps : int;
  cleared : int;
  elapsed_ms : float;
}

type state = {
  step : int;
  pushes : int;
  sweeps : int;
  cleared : int;
  progress : Progress.t;
  walker : Sweep.t;
  previous : Flock.blob list;
  quiet_goals : int option;
  lane : Sweep.lane_mark option;
  sweep_started_ms : float;
  sweep_wool : int;
  last_wool : int;
  started_ms : float;
}

type next = Going of state | Ended of (summary, Failure.cause) result

let ms_per_s = 1000.

let tally steps st =
  let s = (steps.now () -. st.started_ms) /. ms_per_s in
  Printf.sprintf
    "%d sweeps, %d steps (%d pushes), %d screens cleared, in %.1f s" st.sweeps
    st.step st.pushes st.cleared s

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
  steps.log
    (Printf.sprintf
       "SwSh herd %d (%s): %d in the pen, %d landed; tracked %s -> %s; look \
        %.0f ms, move %.0f ms, moved %.0f ms%s."
       st.step (Sweep.describe st.walker) (List.length look.wool) look.landed
       tracked what look_ms took_ms held.moved_ms
       (if held.stalled then ", stalled" else ""))

(* Lanes: a line each, from the first step toward a lane's goals to the last. *)
let follow_lanes steps st ~current =
  let walker = if current then st.walker else { st.walker with goals = [] } in
  let lane, line =
    Sweep.lane_change walker st.lane ~now:(steps.now ()) ~wool:st.last_wool
  in
  Option.iter steps.log line;
  { st with lane }

let lane_ended steps st = follow_lanes steps st ~current:false

let start_sweep steps (herd : Swsh_rules.herd) st =
  if st.progress.sweeps_since_progress >= herd.max_sweeps then
    fail steps st "herd_stalled"
      (Printf.sprintf "no progress in %d sweeps" herd.max_sweeps)
  else
    let number = st.sweeps + 1 in
    let walker =
      Sweep.start ~number ~south_wall:herd.south_wall ~lanes:herd.lanes
        ~lane_ms:herd.lane_ms st.walker.position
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
    (Sweep.sweep_line ~number:st.walker.number
       ~ms:(steps.now () -. st.sweep_started_ms)
       ~wool:(st.sweep_wool, st.last_wool));
  if st.progress.seen = 0 then finish steps st ~reason:"the pen is empty"
  else start_sweep steps herd st

let on_ok f = function Ok v -> f v | Error cause -> Ended (Error cause)

let walked steps st look ~tracked ~look_ms (s : Sweep.step) ((held, _) as moved)
    =
  let walker, ended =
    Sweep.after_step st.walker s ~moved_ms:held.moved_ms ~stalled:held.stalled
  in
  log_step steps st look ~tracked ~what:(Sweep.step_text s ended) ~look_ms moved;
  Going { st with walker; progress = Progress.chase_started st.progress }

let sweep_step steps (herd : Swsh_rules.herd) st look ~tracked ~look_ms =
  match Sweep.next_step st.walker ~step_ms:herd.step_ms with
  | None -> sweep_done steps herd st
  | Some s ->
      perform steps ~heading_deg:s.heading_deg ~hold_ms:s.hold_ms ~settle_ms:0
      |> on_ok (walked steps st look ~tracked ~look_ms s)

let chased st (target : Flock.blob) (move : Push.move) (held : held) =
  let pushing = move.kind = Push.Push in
  let at : Push.point = { x = target.x; y = target.y } in
  let heading_deg = move.heading_deg and moved_ms = held.moved_ms in
  {
    st with
    walker = Sweep.chased st.walker ~heading_deg ~moved_ms;
    progress = Progress.moved st.progress at ~pushing;
    pushes = (if pushing then st.pushes + 1 else st.pushes);
  }

let chase_move steps st look ~player ~tracked ~look_ms (target : Flock.blob) =
  let move = Push.move_toward ~player target in
  perform steps ~heading_deg:move.heading_deg ~hold_ms:move.hold_ms
    ~settle_ms:move.settle_ms
  |> on_ok (fun ((held, _) as moved) ->
         let what = Push.describe move target in
         log_step steps st look ~tracked ~what ~look_ms moved;
         Going (chased st target move held))

let blacklist steps st (at : Push.point) =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: the target at (%.0f, %.0f) has not moved in %d steps; \
        ignoring its spot for %d steps."
       st.step at.x at.y st.progress.still Progress.blacklist_steps);
  Going { st with progress = Progress.avoid st.progress ~step:st.step at }

let aim steps st look ~player ~tracked ~look_ms (target : Flock.blob) =
  let at : Push.point = { x = target.x; y = target.y } in
  let progress = Progress.chasing (Progress.sighting st.progress at) in
  let st = { st with progress } in
  if Progress.stuck progress then blacklist steps st at
  else chase_move steps st look ~player ~tracked ~look_ms target

(* Wool in the player's column ahead, on the way to the far wall, is pushed by
   the walk itself. *)
let in_lane_ahead st ~(player : Push.point) (b : Flock.blob) =
  match st.walker.goals with
  | { kind = Far_wall; _ } :: _ ->
      Float.abs (b.x -. player.x) < b.radius +. Push.clearance_px
      && b.y < player.y
  | _ -> false

let quiet steps herd st look ~tracked ~look_ms =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: no progress in %d chase steps; walking on to the %s."
       st.step herd.Swsh_rules.stall_steps (Sweep.describe st.walker));
  let st = { st with quiet_goals = Some (List.length st.walker.goals) } in
  sweep_step steps herd st look ~tracked ~look_ms

let decide steps herd st look ~look_ms ~tracked =
  let step = st.step + 1 in
  let walker = Sweep.settle st.walker in
  let progress = Progress.expire st.progress ~step in
  let st =
    follow_lanes steps { st with step; walker; progress } ~current:true
  in
  let player = Option.value look.player ~default:Push.usual_player in
  let targets = Push.targets ~avoid:(Progress.avoids progress) look.wool in
  let quiet_now = st.quiet_goals = Some (List.length walker.goals) in
  let off_lane =
    List.filter (fun b -> not (in_lane_ahead st ~player b)) targets
  in
  match Push.nearest ~player off_lane with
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
  steps.log
    (Printf.sprintf
       "SwSh herd %d: the screen left the field (a dialog, fade or battle); \
        clearing it."
       st.step);
  match steps.clear_screen () with
  | Error cause -> Ended (Error cause)
  | Ok () ->
      let st = lane_ended steps { st with cleared = st.cleared + 1 } in
      await_field steps herd st ~since:(steps.now ())

let observe steps herd st look ~look_ms =
  let tracked = Track.describe ~before:st.previous ~after:look.wool in
  let progress = Progress.note_look st.progress look.wool in
  let last_wool = List.length look.wool in
  let st = { st with progress; previous = look.wool; last_wool } in
  decide steps herd st look ~look_ms ~tracked

let look_and_act steps herd st =
  let t0 = steps.now () in
  let look = steps.look () in
  let look_ms = steps.now () -. t0 in
  if look.on_field then observe steps herd st look ~look_ms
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
  let st =
    {
      step = 0;
      pushes = 0;
      sweeps = 0;
      cleared = 0;
      progress = Progress.start;
      walker =
        Sweep.start ~number:0 ~south_wall:herd.south_wall ~lanes:0
          ~lane_ms:herd.lane_ms Sweep.origin;
      previous = [];
      quiet_goals = None;
      lane = None;
      sweep_started_ms = now;
      sweep_wool = 0;
      last_wool = 0;
      started_ms = now;
    }
  in
  loop steps herd (await_field steps herd st ~since:now)

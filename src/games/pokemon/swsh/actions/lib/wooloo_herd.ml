module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push
module Progress = Wooloo_progress
module Sweep = Wooloo_sweep
module Failure = Engine_run.Failure

type look = {
  on_field : bool;
  wool : Flock.blob list;
  player : Push.point option;
}

type game_steps = {
  look : unit -> look;
  hold : heading_deg:float -> hold_ms:int -> (unit, Failure.cause) result;
  walk_to_wall :
    heading_deg:float -> max_ms:int -> (unit, Failure.cause) result;
  wait : int -> unit;
  in_control : unit -> bool;
  now : unit -> float;
  log : string -> unit;
}

type summary = { steps : int; pushes : int; sweeps : int; elapsed_ms : float }

let ms_per_s = 1000.
let settle_ms = 150

type state = {
  step : int;
  pushes : int;
  sweeps : int;
  progress : Progress.t;
  looked_from_south : bool;
  start_row_ms : int option;
  started_ms : float;
}

type next =
  | Chasing of state
  | Sweeping of state
  | Ended of (summary, Failure.cause) result

let elapsed_s steps since = (steps.now () -. since) /. ms_per_s

let tally steps st =
  let s = elapsed_s steps st.started_ms in
  let per_step = if st.step > 0 then s /. float_of_int st.step else 0. in
  Printf.sprintf "%d sweeps, %d steps (%d pushes) in %.1f s, %.2f s a step"
    st.sweeps st.step st.pushes s per_step

let finish steps st ~reason =
  steps.log (Printf.sprintf "SwSh herd: %s after %s." reason (tally steps st));
  let elapsed_ms = steps.now () -. st.started_ms in
  Ended
    (Ok { steps = st.step; pushes = st.pushes; sweeps = st.sweeps; elapsed_ms })

let fail steps st code what =
  let detail = Printf.sprintf "%s; %s" what (tally steps st) in
  steps.log ("SwSh herd: " ^ detail);
  Ended (Error (Failure.cause code detail))

let perform steps ~heading_deg ~hold_ms ~settle_ms =
  let t0 = steps.now () in
  Result.map
    (fun () ->
      steps.wait settle_ms;
      steps.now () -. t0)
    (steps.hold ~heading_deg ~hold_ms)

let noted st look =
  { st with progress = Progress.note_look st.progress look.wool }

let targets st look =
  Push.targets ~avoid:(Progress.avoids st.progress) look.wool

let log_move steps st look ~player (target : Flock.blob) (move : Push.move)
    ~look_ms ~move_ms =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: %d wool, player (%.0f, %.0f), target (%.0f, %.0f) r %.0f \
        -> %s %.0f deg %d ms, settle %d ms; look %.0f ms, move %.0f ms; no \
        progress for %d."
       st.step (List.length look.wool) player.Push.x player.y target.x target.y
       target.radius (Push.kind_name move.kind) move.heading_deg move.hold_ms
       move.settle_ms look_ms move_ms st.progress.since_progress)

let push_target steps st look ~player ~look_ms (target : Flock.blob) =
  let move = Push.move_toward ~player target in
  match
    perform steps ~heading_deg:move.heading_deg ~hold_ms:move.hold_ms
      ~settle_ms:move.settle_ms
  with
  | Error cause -> Ended (Error cause)
  | Ok move_ms ->
      log_move steps st look ~player target move ~look_ms ~move_ms;
      let pushing = move.kind = Push.Push in
      let at : Push.point = { x = target.x; y = target.y } in
      Chasing
        {
          st with
          progress = Progress.moved st.progress at ~pushing;
          pushes = (if pushing then st.pushes + 1 else st.pushes);
        }

let in_control_or_end steps st next =
  if steps.in_control () then next else finish steps st ~reason:"control lost"

let blacklist steps st (at : Push.point) =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: the target at (%.0f, %.0f) has not moved in %d steps; \
        ignoring its spot for %d steps."
       st.step at.x at.y st.progress.still Progress.blacklist_steps);
  let st = { st with progress = Progress.avoid st.progress ~step:st.step at } in
  in_control_or_end steps st (Chasing st)

let aim steps st look ~player ~look_ms (target : Flock.blob) =
  let at : Push.point = { x = target.x; y = target.y } in
  let st = { st with progress = Progress.sighting st.progress at } in
  if Progress.stuck st.progress then blacklist steps st at
  else push_target steps st look ~player ~look_ms target

let nothing_in_view steps st look =
  steps.log
    (Printf.sprintf "SwSh herd %d: %d wool, none to herd; sweeping again."
       st.step (List.length look.wool));
  let st = { st with progress = Progress.lost_sight st.progress } in
  in_control_or_end steps st (Sweeping st)

let act steps st look ~look_ms =
  let step = st.step + 1 in
  let st = { st with step; progress = Progress.expire st.progress ~step } in
  let player = Option.value look.player ~default:Push.usual_player in
  match Push.nearest ~player (targets st look) with
  | None -> nothing_in_view steps st look
  | Some target -> aim steps st look ~player ~look_ms target

let judge steps (herd : Swsh_rules.herd) st look ~look_ms =
  let st = noted st look in
  if not look.on_field then finish steps st ~reason:"the field gave way"
  else if st.progress.since_progress > herd.stall_steps then (
    steps.log
      (Printf.sprintf "SwSh herd %d: no progress in %d steps; sweeping again."
         st.step herd.stall_steps);
    Sweeping st)
  else act steps st look ~look_ms

let chase steps (herd : Swsh_rules.herd) st =
  if st.step >= herd.max_steps then
    fail steps st "herd_out_of_steps" "the field did not give way"
  else
    let t0 = steps.now () in
    let look = steps.look () in
    judge steps herd st look ~look_ms:(steps.now () -. t0)

let chase_again st = { st with progress = Progress.chase_started st.progress }

type leg_result = Going of Sweep.tally * state | Stopped of next

(* A look during a sweep: counted for progress; off the field, the end. *)
let sweep_look steps st on_look =
  let look = steps.look () in
  let st = noted st look in
  if look.on_field then on_look look st
  else Stopped (finish steps st ~reason:"the field gave way")

let lane_started steps sw st =
  sweep_look steps st (fun look st ->
      let wool = List.length look.wool in
      Going (Sweep.lane_started sw ~now:(steps.now ()) ~wool, st))

let lane_ended steps sw st lane =
  sweep_look steps st (fun look st ->
      let wool = List.length look.wool in
      let sw, line = Sweep.lane_ended sw ~now:(steps.now ()) ~lane ~wool in
      steps.log line;
      Going (sw, st))

(* A sweep after the first looks from the start row first: the camera faces
   north, so most of the pen is in view. Wool there is chased before the
   lanes, once in a row. *)
let chase_from_start_row steps sw st seen =
  steps.log
    (Printf.sprintf
       "SwSh herd %s: %d wool to herd from the start row; chasing them."
       (Sweep.name sw) seen);
  Stopped (Chasing (chase_again { st with looked_from_south = true }))

let seen_from_start_row steps sw look st =
  match List.length (targets st look) with
  | 0 -> Going (sw, st)
  | seen -> chase_from_start_row steps sw st seen

let before_leg steps sw st (leg : Sweep.leg) =
  match leg.purpose with
  | Lane_north _ -> lane_started steps sw st
  | _ -> Going (sw, st)

(* The first sweep's first lane goes north from the start row by the west
   wall: how long it took finds that row again on later sweeps. *)
let after_leg steps (sw : Sweep.tally) st (leg : Sweep.leg) ~took_ms =
  match leg.purpose with
  | Lane_south n -> lane_ended steps sw st n
  | Lane_north 0 when sw.number = 1 && Option.is_none st.start_row_ms ->
      Going
        (sw, { st with start_row_ms = Some (Sweep.back_ms ~walked_ms:took_ms) })
  | p when Sweep.at_start_row p && sw.number > 1 && not st.looked_from_south ->
      sweep_look steps st (seen_from_start_row steps sw)
  | _ -> Going (sw, st)

let hold_for (leg : Sweep.leg) ~walked_ms =
  match leg.stop with
  | Mirror -> min leg.hold_ms (Sweep.back_ms ~walked_ms)
  | Wall | Timed -> leg.hold_ms

let walk_leg steps (leg : Sweep.leg) ~hold_ms =
  let t0 = steps.now () in
  let walked =
    match leg.stop with
    | Wall -> steps.walk_to_wall ~heading_deg:leg.heading_deg ~max_ms:hold_ms
    | (Timed | Mirror) when hold_ms <= 0 -> Ok ()
    | Timed | Mirror ->
        Result.map ignore
          (perform steps ~heading_deg:leg.heading_deg ~hold_ms ~settle_ms)
  in
  Result.map (fun () -> steps.now () -. t0) walked

let end_sweep steps sw st =
  steps.log (Sweep.sweep_line sw ~now:(steps.now ()));
  Chasing (chase_again { st with looked_from_south = false })

(* [walked_ms]: how long the last wall leg took, for a mirror leg after it. *)
let rec run_legs steps sw st ~walked_ms = function
  | [] -> end_sweep steps sw st
  | leg :: rest -> (
      match before_leg steps sw st leg with
      | Stopped next -> next
      | Going (sw, st) -> walk_then steps sw st ~walked_ms leg rest)

and walk_then steps sw st ~walked_ms (leg : Sweep.leg) rest =
  let hold_ms = hold_for leg ~walked_ms in
  match walk_leg steps leg ~hold_ms with
  | Error cause -> Ended (Error cause)
  | Ok took_ms -> (
      steps.log (Sweep.leg_line sw leg ~hold_ms ~took_ms);
      let walked_ms = if leg.stop = Wall then took_ms else walked_ms in
      match after_leg steps sw st leg ~took_ms with
      | Stopped next -> next
      | Going (sw, st) -> run_legs steps sw st ~walked_ms rest)

let sweep steps (herd : Swsh_rules.herd) st =
  if st.progress.sweeps_since_progress >= herd.max_sweeps then
    fail steps st "herd_stalled"
      (Printf.sprintf "no progress in %d sweeps" herd.max_sweeps)
  else
    let number = st.sweeps + 1 in
    let offset = Sweep.offset ~sweep:number in
    let st =
      { st with sweeps = number; progress = Progress.sweep_started st.progress }
    in
    let sw = Sweep.start_tally ~number ~now:(steps.now ()) in
    let start_row_ms = if number > 1 then st.start_row_ms else None in
    run_legs steps sw st ~walked_ms:0.
      (Sweep.legs ~south_wall:herd.south_wall ~start_row_ms ~lanes:herd.lanes
         ~lane_ms:herd.lane_ms ~offset)

(* The X menu the save's control check opens fades out over the first frames,
   and a frame of its pastel fade is not the field: the herd waits that long
   for the field before failing. *)
let field_wait_ms = 5000.
let field_poll_ms = 250

let rec await_field steps st =
  if (steps.look ()).on_field then Sweeping st
  else if steps.now () -. st.started_ms < field_wait_ms then (
    steps.wait field_poll_ms;
    await_field steps st)
  else fail steps st "herd_no_field" "the field did not show"

let rec loop steps herd = function
  | Chasing st -> loop steps herd (chase steps herd st)
  | Sweeping st -> loop steps herd (sweep steps herd st)
  | Ended result -> result

let run steps herd =
  let st =
    {
      step = 0;
      pushes = 0;
      sweeps = 0;
      progress = Progress.start;
      looked_from_south = false;
      start_row_ms = None;
      started_ms = steps.now ();
    }
  in
  loop steps herd (await_field steps st)

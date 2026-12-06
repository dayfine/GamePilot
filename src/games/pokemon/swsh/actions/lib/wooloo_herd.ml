module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push
module Failure = Engine_run.Failure

type look = {
  on_field : bool;
  wool : Flock.blob list;
  player : Push.point option;
}

type game_steps = {
  look : unit -> look;
  hold : heading_deg:float -> hold_ms:int -> (unit, Failure.cause) result;
  wait : int -> unit;
  in_control : unit -> bool;
  now : unit -> float;
  log : string -> unit;
}

type summary = { steps : int; pushes : int; elapsed_ms : float }

(* A target within this of the last step's target is the same one, unmoved. *)
let still_px = 40.

(* A blacklisted spot hides the blobs within this of it. *)
let avoid_px = 120.
let blacklist_after = 4
let blacklist_steps = 15
let ms_per_s = 1000.

type spot = { at : Push.point; until_step : int }

type state = {
  step : int;
  pushes : int;
  since_progress : int;
  fewest_wool : int option;
  last_target : Push.point option;
  still : int;
  pushed : Push.point option;
  avoided : spot list;
  empty_looks : int;
  started_ms : float;
}

type next = Continue of state | Ended of (summary, Failure.cause) result

let within px (a : Push.point) (b : Push.point) =
  Float.abs (a.x -. b.x) <= px && Float.abs (a.y -. b.y) <= px

let centre (b : Flock.blob) : Push.point = { x = b.x; y = b.y }

let rolled_away st look =
  match st.pushed with
  | None -> false
  | Some spot ->
      not (List.exists (fun b -> within still_px spot (centre b)) look.wool)

let fewer_than_ever st count =
  match st.fewest_wool with Some f -> count > 0 && count < f | None -> false

let note_look st look =
  let count = List.length look.wool in
  let progress = rolled_away st look || fewer_than_ever st count in
  let fewest_wool =
    match st.fewest_wool with
    | _ when count = 0 -> st.fewest_wool
    | Some f -> Some (min f count)
    | None -> Some count
  in
  let since_progress = if progress then 0 else st.since_progress + 1 in
  { st with fewest_wool; since_progress; pushed = None }

let elapsed_s steps st = (steps.now () -. st.started_ms) /. ms_per_s

let tally steps st =
  let s = elapsed_s steps st in
  let per_step = if st.step > 0 then s /. float_of_int st.step else 0. in
  Printf.sprintf "%d steps (%d pushes) in %.1f s, %.2f s a step" st.step
    st.pushes s per_step

let finish steps st ~reason =
  steps.log (Printf.sprintf "SwSh herd: %s after %s." reason (tally steps st));
  Ended
    (Ok
       {
         steps = st.step;
         pushes = st.pushes;
         elapsed_ms = steps.now () -. st.started_ms;
       })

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

(* With nothing to herd in view: check control and back off south, then sweep
   west, then east. *)
type search_move = { name : string; heading : float; ms : int }

let back_off = { name = "back off"; heading = 180.; ms = 2500 }
let sweep_west = { name = "sweep west"; heading = 270.; ms = 1500 }
let sweep_east = { name = "sweep east"; heading = 90.; ms = 3000 }
let search_settle_ms = 150
let search_rounds = 3

let search_move n =
  match n mod search_rounds with
  | 0 -> back_off
  | 1 -> sweep_west
  | _ -> sweep_east

let log_search steps st look (s : search_move) ~look_ms ~move_ms =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: %d wool, none to herd -> %s %.0f deg %d ms; look %.0f \
        ms, move %.0f ms."
       st.step (List.length look.wool) s.name s.heading s.ms look_ms move_ms)

let searched st =
  Continue
    { st with empty_looks = st.empty_looks + 1; last_target = None; still = 0 }

let sweep steps st look ~look_ms (s : search_move) =
  let moved =
    perform steps ~heading_deg:s.heading ~hold_ms:s.ms
      ~settle_ms:search_settle_ms
  in
  match moved with
  | Error cause -> Ended (Error cause)
  | Ok move_ms ->
      log_search steps st look s ~look_ms ~move_ms;
      searched st

let search steps st look ~look_ms =
  let first = st.empty_looks mod search_rounds = 0 in
  if first && not (steps.in_control ()) then
    finish steps st ~reason:"control lost"
  else sweep steps st look ~look_ms (search_move st.empty_looks)

let blacklist steps st (at : Push.point) =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: the target at (%.0f, %.0f) has not moved in %d steps; \
        ignoring its spot for %d steps."
       st.step at.x at.y st.still blacklist_steps);
  let st =
    {
      st with
      avoided = { at; until_step = st.step + blacklist_steps } :: st.avoided;
      still = 0;
      last_target = None;
    }
  in
  if steps.in_control () then Continue st
  else finish steps st ~reason:"control lost"

let log_move steps st look ~player (target : Flock.blob) (move : Push.move)
    ~look_ms ~move_ms =
  steps.log
    (Printf.sprintf
       "SwSh herd %d: %d wool, player (%.0f, %.0f), target (%.0f, %.0f) r %.0f \
        -> %s %.0f deg %d ms, settle %d ms; look %.0f ms, move %.0f ms; no \
        progress for %d."
       st.step (List.length look.wool) player.Push.x player.y target.x target.y
       target.radius (Push.kind_name move.kind) move.heading_deg move.hold_ms
       move.settle_ms look_ms move_ms st.since_progress)

let moved st target (move : Push.move) =
  let pushing = move.kind = Push.Push in
  {
    st with
    last_target = Some (centre target);
    pushed = (if pushing then Some (centre target) else None);
    pushes = (if pushing then st.pushes + 1 else st.pushes);
    empty_looks = 0;
  }

let push_target steps st look ~player ~look_ms target =
  let move = Push.move_toward ~player target in
  match
    perform steps ~heading_deg:move.heading_deg ~hold_ms:move.hold_ms
      ~settle_ms:move.settle_ms
  with
  | Error cause -> Ended (Error cause)
  | Ok move_ms ->
      log_move steps st look ~player target move ~look_ms ~move_ms;
      Continue (moved st target move)

let aim steps st look ~player ~look_ms (target : Flock.blob) =
  let at = centre target in
  let still =
    match st.last_target with
    | Some last when within still_px last at -> st.still + 1
    | _ -> 0
  in
  let st = { st with still } in
  if still >= blacklist_after then blacklist steps st at
  else push_target steps st look ~player ~look_ms target

let act steps st look ~look_ms =
  let st =
    {
      st with
      step = st.step + 1;
      avoided = List.filter (fun s -> s.until_step > st.step) st.avoided;
    }
  in
  let avoid b =
    List.exists (fun s -> within avoid_px s.at (centre b)) st.avoided
  in
  let player = Option.value look.player ~default:Push.usual_player in
  match Push.nearest ~player (Push.targets ~avoid look.wool) with
  | None -> search steps st look ~look_ms
  | Some target -> aim steps st look ~player ~look_ms target

(* The X menu the save's control check opens fades out over the first frames,
   and a frame of its pastel fade is not the field: the first step waits that
   long for the field before failing. *)
let field_wait_ms = 5000.
let field_poll_ms = 250

let judge steps (herd : Swsh_rules.herd) st look ~look_ms =
  if
    (not look.on_field) && st.step = 0
    && steps.now () -. st.started_ms < field_wait_ms
  then (
    steps.wait field_poll_ms;
    Continue st)
  else
    let st = note_look st look in
    if (not look.on_field) && st.step = 0 then
      fail steps st "herd_no_field" "the first frame was not the field"
    else if not look.on_field then finish steps st ~reason:"the field gave way"
    else if st.since_progress > herd.stall_steps then
      fail steps st "herd_stalled"
        (Printf.sprintf "no progress in %d steps" herd.stall_steps)
    else act steps st look ~look_ms

let step steps (herd : Swsh_rules.herd) st =
  if st.step >= herd.max_steps then
    fail steps st "herd_out_of_steps" "the field did not give way"
  else
    let t0 = steps.now () in
    let look = steps.look () in
    judge steps herd st look ~look_ms:(steps.now () -. t0)

let rec loop steps herd st =
  match step steps herd st with
  | Continue st -> loop steps herd st
  | Ended result -> result

let run steps herd =
  loop steps herd
    {
      step = 0;
      pushes = 0;
      since_progress = 0;
      fewest_wool = None;
      last_target = None;
      still = 0;
      pushed = None;
      avoided = [];
      empty_looks = 0;
      started_ms = steps.now ();
    }

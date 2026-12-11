module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

(* A read missed after a whole hold (no battle) takes the spot the hold should
   have reached: [speed] x [hold_ms] along [heading], at most [limit] times in
   a row: map icons can hold the match under the reader's bar while the player
   stands where the hold aimed. *)
let limit = 2
let ms_per_s = 1000.0
let half_turn_deg = 180.0
let degrees_to_radians = Float.pi /. half_turn_deg

let hold_px (physics : Stick_walk.Move_physics.t) ~hold_ms =
  physics.speed *. float_of_int hold_ms /. ms_per_s

let reckon physics (from : Leg.point) ~heading ~hold_ms : Leg.point =
  let d = hold_px physics ~hold_ms in
  let h = heading *. degrees_to_radians in
  { x = from.x +. (d *. Float.sin h); y = from.y -. (d *. Float.cos h) }

let point_text = Walk_reads.point_text

(* A read farther from the last one than the move could have gone is a
   misread ({!Walk_reads.read_near}), not a reason for a long correction. *)
let slack_px = 25.0
let reach_factor = 1.5

let reach_px physics ~hold_ms =
  (hold_px physics ~hold_ms *. reach_factor) +. slack_px

let read_near steps physics ~from ~hold_ms =
  Walk_reads.read_near steps ~reach:(reach_px physics ~hold_ms) ~from ~hold_ms

let log_reckon (steps : Walk_reads.game_steps) ~from ~heading ~hold_ms ~reckoned
    est =
  steps.log
    (Printf.sprintf
       "no trusted read after the hold; going on from %s, %.0f deg x %d ms \
        from %s (estimate %d of %d)."
       (point_text (Some est)) heading hold_ms (point_text (Some from))
       (reckoned + 1) limit)

let reckoned_pos steps physics ~from ~heading ~hold_ms ~reckoned =
  match from with
  | Some f when reckoned < limit ->
      let est = reckon physics f ~heading ~hold_ms in
      log_reckon steps ~from:f ~heading ~hold_ms ~reckoned est;
      (Some est, reckoned + 1)
  | _ -> (None, reckoned)

(* A read off the hold's dead-reckoned end is read again, then checked on
   the map ({!Walk_reads.check_reckoned}). *)
let check_reckoned steps physics ~heading ~hold_ms = function
  | Some p, Some f ->
      Walk_reads.check_reckoned steps
        ~reach:(reach_px physics ~hold_ms)
        ~from:f
        ~reckoned:(reckon physics f ~heading ~hold_ms)
        ~hold_px:(hold_px physics ~hold_ms) p
  | pos, _ -> Ok pos

let checked_read steps physics ~from ~heading ~hold_ms =
  let* read = read_near steps physics ~from ~hold_ms in
  check_reckoned steps physics ~heading ~hold_ms (read, from)

let read_or_reckon_map_checks =
  Walk_reads.read_near_map_checks + Walk_reads.check_reckoned_map_checks

let read_or_reckon steps physics ~from ~heading ~hold_ms ~reckoned =
  let* pos = checked_read steps physics ~from ~heading ~hold_ms in
  match pos with
  | Some _ -> Ok (pos, 0)
  | None -> Ok (reckoned_pos steps physics ~from ~heading ~hold_ms ~reckoned)

let log_battle_estimate (steps : Walk_reads.game_steps) ~from ~hold_ms est =
  steps.log
    (Printf.sprintf
       "no trusted read after the battle; going on from %s, %d ms into the \
        hold from %s (an estimate)."
       (point_text (Some est)) hold_ms (point_text (Some from)))

(* A battle leaves the player where the ride stopped: on the ridden part, from
   [from] to its dead-reckoned end, short of it after a stall. A read over
   [battle_slack_px] off that line jumped, and only the map check moves the walk there (around the
   ridden part's end, within the hold's reach): a minimap read again can
   repeat the same bias. *)
let battle_slack_px = 15.0

let log_battle_jump (steps : Walk_reads.game_steps) ~from ~ridden_end p =
  steps.log
    (Printf.sprintf
       "read %s after the battle is %.0f px off the ride from %s to %s (at \
        most %.0f): checking on the map."
       (point_text (Some p))
       (Leg_line.distance (from, ridden_end) p)
       (point_text (Some from))
       (point_text (Some ridden_end))
       battle_slack_px)

(* A read the map check gave (a repeated jump read on the map) is not checked
   on the map again. *)
let battle_read steps physics ~from ~heading ~hold_ms =
  let* read, source =
    Walk_reads.read_near_from steps
      ~reach:(reach_px physics ~hold_ms)
      ~from:(Some from) ~hold_ms
  in
  let ridden_end = reckon physics from ~heading ~hold_ms in
  match (read, source) with
  | Some p, Walk_reads.Minimap
    when Leg_line.distance (from, ridden_end) p > battle_slack_px ->
      log_battle_jump steps ~from ~ridden_end p;
      Walk_reads.map_check steps
        ~around:(ridden_end, reach_px physics ~hold_ms)
        ~fallback:"the read is not taken"
  | _ -> Ok read

let no_battle_read (steps : Walk_reads.game_steps) physics ~from:f ~heading
    ~hold_ms ~reckoned =
  if hold_ms = 0 then (
    steps.log
      (Printf.sprintf "no read after the battle; going on from %s."
         (point_text (Some f)));
    (Some f, reckoned))
  else
    let est = reckon physics f ~heading ~hold_ms in
    log_battle_estimate steps ~from:f ~hold_ms est;
    (Some est, reckoned + 1)

(* One: [battle_read] checks a jump on the map only when [read_near_from] did
   not. *)
let after_battle_map_checks = Walk_reads.read_near_map_checks

let after_battle (steps : Walk_reads.game_steps) physics ~from ~heading ~hold_ms
    ~reckoned =
  match from with
  | None ->
      let* read = steps.read_position ~last:None in
      Ok (read, 0)
  | Some f -> (
      let* read = battle_read steps physics ~from:f ~heading ~hold_ms in
      match read with
      | Some _ -> Ok (read, 0)
      | None ->
          Ok (no_battle_read steps physics ~from:f ~heading ~hold_ms ~reckoned))

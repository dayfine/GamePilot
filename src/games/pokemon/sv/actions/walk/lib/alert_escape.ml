module Mark = Sv_readers.Alert_mark

let focal_px = Sv_rules.Camera_focal.full_hd_px
let centre_x = 960.
let half_turn_deg = 180.
let degrees rad = rad *. half_turn_deg /. Float.pi

let bearing mark =
  let x, _ = Mark.centre mark in
  degrees (atan ((x -. centre_x) /. focal_px))

(* A mark is kept at least this far off the way ahead: the hand drive turned
   from marks 3, 11, 16 and 29 degrees off it, to 45-70 degrees. The least of
   those: the meadow simulator's chargers are cleared at 45 as at 60, and a
   smaller swing keeps the walk nearer its line. *)
let clear_deg = 45.

(* Turns to avoid are small (the user: "15-30 deg, not 60-90"): runs from
   chargers at 55 to 90 degrees ended far off their lines. A run from a "!"
   turns 45 degrees at most. *)
let max_turn_deg = 45.

(* A mark shows for about 0.7 s and the charge goes on after it. *)
let hold_ms = 2000.

(* Two frames show one mark when they are this close in time and place. *)
let same_frame_gap_ms = 120.
let same_mark_deg = 6.

(* A stick this small is a pause in the recording: the walk heads nowhere. *)
let still = 0.2

type running =
  | Away of float  (** from a mark near the way ahead: the turn held *)
  | Past of float  (** a mark at the side: its side, 1 right and -1 left *)

type t = {
  last : (float * float) option;  (** the last frame's mark: time, bearing *)
  running : (running * float) option;  (** and the time its mark last showed *)
}

let calm = { last = None; running = None }

let confirmed t ~t_ms at =
  match t.last with
  | Some (seen_ms, seen_at) ->
      t_ms -. seen_ms <= same_frame_gap_ms
      && Float.abs (at -. seen_at) <= same_mark_deg
  | None -> false

let clamp deg = Float.max (-.max_turn_deg) (Float.min max_turn_deg deg)

(* A turn past the mark's other side, capped, must still leave it this far off
   the way ahead to count as a run from it. Once running at [max_turn_deg],
   hysteresis down to [keep_clear_deg] prevents rapid side-to-side flipping. *)
let least_clear_deg = 35.
let keep_clear_deg = 25.

(* How a run's two sides are judged: the room each keeps from the plane's
   hazards (not negative: 1 s kept), and the turn the walk would rather hold
   (toward its line and goal). *)
type sides = { room : float -> float; prefer : float }

let no_sides = { room = (fun _ -> Float.infinity); prefer = Float.nan }

(* Turns past a mark on one side ([side] 1: the mark left of the way), from
   the full [clear_deg] down to [least_clear_deg] in [clear_step] steps,
   capped; those that still leave it [least_clear_deg] off. *)
let clear_step = 5.

let past ~stick_deg ~at side =
  let steps = int_of_float ((clear_deg -. least_clear_deg) /. clear_step) in
  List.init (steps + 1) (fun i ->
      clamp
        (at
        -. (side *. (clear_deg -. (clear_step *. float_of_int i)))
        -. stick_deg))
  |> List.filter (fun d ->
         Float.abs (at -. (stick_deg +. d)) >= least_clear_deg)

(* A mark within this many degrees of straight ahead has no clear side yet, so
   either escape side may be chosen toward [sides.prefer]. *)
let dead_ahead_deg = 5.

let pick_nearer sides a b =
  if Float.is_nan sides.prefer then a
  else if Float.abs (a -. sides.prefer) <= Float.abs (b -. sides.prefer) then a
  else b

let roomiest_of sides first rest =
  List.fold_left
    (fun b d -> if sides.room d > sides.room b then d else b)
    first rest

(* The turn that leaves a mark at [at] [clear_deg] off the way ahead: on the
   side it is already off, or toward [sides.prefer] (else the line's side) when
   it is nearly dead ahead. When a hazard blocks that turn, try a smaller turn
   on the same side down to [least_clear_deg], then the other side, else the
   turn with the most room. *)
let away ?(sides = no_sides) ~stick_deg ~held ~off_line at =
  let off = at -. (stick_deg +. held) in
  let mark_side =
    if off > 0. then 1.
    else if off < 0. then -1.
    else if off_line > 0. then 1.
    else -1.
  in
  let own = clamp (at -. (mark_side *. clear_deg) -. stick_deg) in
  let own_turns = past ~stick_deg ~at mark_side in
  let others = past ~stick_deg ~at (-.mark_side) in
  let roomy d = sides.room d >= 0. in
  let clears d = Float.abs (at -. (stick_deg +. d)) >= least_clear_deg in
  if roomy own && clears own then
    match List.find_opt roomy others with
    | Some other when Float.abs off <= dead_ahead_deg ->
        pick_nearer sides own other
    | _ -> own
  else
    match List.find_opt roomy (own_turns @ others) with
    | Some d -> d
    | None -> roomiest_of sides own (own_turns @ others)

(* What is still being run from at [t_ms]. *)
let current t ~t_ms =
  match t.running with
  | Some (running, seen_ms) when t_ms -. seen_ms <= hold_ms -> Some running
  | _ -> None

(* A run under way keeps its side: the turn it holds is the one preferred. *)
let run_from ?sides t ~t_ms ~stick:(x, y) ~held ~off_line at =
  let stick_deg = degrees (Float.atan2 x y) in
  let off = at -. (stick_deg +. held) in
  match current t ~t_ms with
  | Some (Away deg)
    when Float.abs off >= clear_deg
         || (Float.abs deg >= max_turn_deg && Float.abs off >= keep_clear_deg)
    ->
      Some (Away deg, t_ms)
  | Some (Away deg) when Float.abs off < clear_deg ->
      let sides = Option.map (fun s -> { s with prefer = deg }) sides in
      Some (Away (away ?sides ~stick_deg ~held ~off_line at), t_ms)
  | _ when Float.abs off < clear_deg ->
      Some (Away (away ?sides ~stick_deg ~held ~off_line at), t_ms)
  | _ -> Some (Past (if off > 0. then 1. else -1.), t_ms)

let noticed ?sides t ~t_ms ~stick ~held ~off_line marks =
  match marks with
  | [] -> { t with last = None }
  | mark :: _ ->
      let at = bearing mark in
      let moving = Float.hypot (fst stick) (snd stick) >= still in
      let running =
        if moving && confirmed t ~t_ms at then
          run_from ?sides t ~t_ms ~stick ~held ~off_line at
        else t.running
      in
      { last = Some (t_ms, at); running }

let turned t ~t_ms ~deg = { t with running = Some (Away (clamp deg), t_ms) }

let cleared_by_camera _t ~t_ms ~deg =
  let side = if deg < 0. then 1. else -1. in
  { last = None; running = Some (Past side, t_ms) }

let turn t ~t_ms ~held ~want =
  match current t ~t_ms with
  | Some (Away deg) -> deg
  | Some (Past side) when (want -. held) *. side > 0. -> held
  | Some (Past _) | None -> want

let fleeing t ~t_ms =
  match current t ~t_ms with Some (Away _) -> true | _ -> false

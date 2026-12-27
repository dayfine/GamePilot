module Mark = Sv_readers.Alert_mark

(* The walking camera's focal length, fitted to Pokémon tracks. *)
let focal_px = 1400.
let centre_x = 960.
let half_turn_deg = 180.
let degrees rad = rad *. half_turn_deg /. Float.pi

let bearing mark =
  let x, _ = Mark.centre mark in
  degrees (atan ((x -. centre_x) /. focal_px))

(* A mark is kept at least this far off the way ahead: a gentle 24 deg
   clearance clears a charging Pokémon without throwing the walk metres off
   its corridor line or reacting to side Pokémon already being passed. *)
let clear_deg = 24.
let diverge_min_off_deg = 18.
let max_turn_deg = 45.

(* A mark shows for about 0.7 s; holding 750 ms clears the charge while keeping
   lateral drift small. *)
let hold_ms = 750.

(* Two frames show one mark when they are this close in time and place: two of
   {!Sv_walk_live.Live_dodge_race}'s looks in a row are. *)
let same_frame_gap_ms = 200.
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

(* The turn that leaves a mark at [at] [clear_deg] off the way ahead, on the
   side it is already off, or the line's side when it is dead ahead. *)
let away ~stick_deg ~held ~off_line at =
  let off = at -. (stick_deg +. held) in
  let mark_side =
    if off > 0. then 1.
    else if off < 0. then -1.
    else if off_line > 0. then 1.
    else -1.
  in
  clamp (at -. (mark_side *. clear_deg) -. stick_deg)

(* What is still being run from at [t_ms]. *)
let current t ~t_ms =
  match t.running with
  | Some (running, seen_ms) when t_ms -. seen_ms <= hold_ms -> Some running
  | _ -> None

let run_from t ~t_ms ~stick:(x, y) ~held ~off_line ~diverging at =
  let stick_deg = degrees (Float.atan2 x y) in
  let off = at -. (stick_deg +. held) in
  match current t ~t_ms with
  | Some (Away deg) when Float.abs off >= clear_deg -> Some (Away deg, t_ms)
  | _
    when Float.abs off < clear_deg
         && not (diverging && Float.abs off >= diverge_min_off_deg) ->
      Some (Away (away ~stick_deg ~held ~off_line at), t_ms)
  | _ -> Some (Past (if off > 0. then 1. else -1.), t_ms)

let diverging_outward t at =
  match t.last with
  | Some (_, prev_at) -> Float.abs at > Float.abs prev_at
  | None -> false

let noticed t ~t_ms ~stick ~held ~off_line marks =
  match marks with
  | [] -> { t with last = None }
  | mark :: _ ->
      let at = bearing mark in
      let moving = Float.hypot (fst stick) (snd stick) >= still in
      let running =
        if moving && confirmed t ~t_ms at then
          let diverging = diverging_outward t at in
          run_from t ~t_ms ~stick ~held ~off_line ~diverging at
        else t.running
      in
      { last = Some (t_ms, at); running }

let turned t ~t_ms ~deg = { t with running = Some (Away (clamp deg), t_ms) }

let turn t ~t_ms ~held ~want =
  match current t ~t_ms with
  | Some (Away deg) -> deg
  | Some (Past side) when (want -. held) *. side > 0. -> held
  | Some (Past _) | None -> want

let fleeing t ~t_ms =
  match current t ~t_ms with Some (Away _) -> true | _ -> false

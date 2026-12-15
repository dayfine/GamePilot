module Mark = Sv_readers.Alert_mark

(* The walking camera's focal length, as Wide_berth's fit. *)
let focal_px = 1400.
let centre_x = 960.
let half_turn_deg = 180.
let degrees rad = rad *. half_turn_deg /. Float.pi

let bearing mark =
  let x, _ = Mark.centre mark in
  degrees (atan ((x -. centre_x) /. focal_px))

(* A mark within this of the way ahead is in the Pokémon's charge. *)
let ahead_deg = 25.

(* The escape leaves the mark this far off the way ahead. *)
let clear_deg = 60.
let max_turn_deg = 90.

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

let tallest = function
  | [] -> None
  | (first : Mark.mark) :: rest ->
      Some
        (List.fold_left
           (fun (best : Mark.mark) (m : Mark.mark) ->
             if m.h > best.h then m else best)
           first rest)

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

let run_from t ~t_ms ~stick:(x, y) ~held ~off_line at =
  let stick_deg = degrees (Float.atan2 x y) in
  let off = at -. (stick_deg +. held) in
  match t.running with
  | Some (Away deg, _) when Float.abs off > ahead_deg -> Some (Away deg, t_ms)
  | _ when Float.abs off <= ahead_deg ->
      Some (Away (away ~stick_deg ~held ~off_line at), t_ms)
  | _ -> Some (Past (if off > 0. then 1. else -1.), t_ms)

let noticed t ~t_ms ~stick ~held ~off_line marks =
  match tallest marks with
  | None -> { t with last = None }
  | Some mark ->
      let at = bearing mark in
      let moving = Float.hypot (fst stick) (snd stick) >= still in
      let running =
        if moving && confirmed t ~t_ms at then
          run_from t ~t_ms ~stick ~held ~off_line at
        else t.running
      in
      { last = Some (t_ms, at); running }

let turn t ~t_ms ~held ~want =
  match t.running with
  | Some (_, seen_ms) when t_ms -. seen_ms > hold_ms -> want
  | Some (Away deg, _) -> deg
  | Some (Past side, _) when (want -. held) *. side > 0. -> held
  | Some (Past _, _) | None -> want

let fleeing t ~t_ms =
  match t.running with
  | Some (Away _, seen_ms) -> t_ms -. seen_ms <= hold_ms
  | _ -> false

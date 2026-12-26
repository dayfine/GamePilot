type turn = { deg : float; until_ms : float }

(* [pushed_ms]: since when the sticks sent now are pushed, none while something
   else steers. [tried]: how many turns at this wall; [last_ms]: the end of the
   last one. *)
type t = {
  pushed_ms : float option;
  turn : turn option;
  tried : int;
  last_ms : float;
}

type steering = Own | Elsewhere

let start = { pushed_ms = None; turn = None; tried = 0; last_ms = 0. }

(* Back and aside at once: half the run goes back over ground just run, the
   rest passes a boulder. Chosen, not measured. *)
let away_deg = 120.

(* The first turn, about 1.3 s of running aside. Each later one is longer by the
   same: it first undoes the one before it. Chosen, not measured. *)
let away_ms = 1500.
let sides = 2

(* The longest turn, in first turns: longer would leave the way for good. *)
let longest = 3

(* A stall this long after the last turn is another wall's. The way back to the
   same wall takes about the turn's own time, and the stall 1 s to be seen. *)
let same_wall_ms = 6000.

(* The right side first; nothing here knows which side is open. *)
let next t ~t_ms =
  let tried = if t_ms -. t.last_ms > same_wall_ms then 0 else t.tried in
  let deg = if tried mod sides = 0 then away_deg else -.away_deg in
  let times = min longest (1 + tried) in
  let until_ms = t_ms +. (away_ms *. float_of_int times) in
  {
    pushed_ms = Some t_ms;
    turn = Some { deg; until_ms };
    tried = tried + 1;
    last_ms = until_ms;
  }

let held_ms ~since ~t_ms = function
  | Visual_stall.Moving -> 0.
  | Stalled ms -> Float.min (float_of_int ms) (t_ms -. since)

let over ~t_ms turn = t_ms >= turn.until_ms

let look t ~t_ms steering verdict =
  match (steering, t.pushed_ms) with
  | Elsewhere, _ -> { t with pushed_ms = None; turn = None }
  | Own, None -> { t with pushed_ms = Some t_ms }
  | Own, Some since ->
      if held_ms ~since ~t_ms verdict >= float_of_int Visual_stall.stall_ms then
        next t ~t_ms
      else if Option.fold ~none:false ~some:(over ~t_ms) t.turn then
        { t with turn = None }
      else t

let on_new_line t ~turn =
  { t with turn = Option.map (fun w -> { w with deg = w.deg +. turn }) t.turn }

let turned_deg t = Option.fold ~none:0. ~some:(fun turn -> turn.deg) t.turn

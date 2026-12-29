(* [deg]: plus {!Sv_motion.Walk_pose.restarted} when it was made. *)
type turn = { deg : float; until_ms : float }

(* [pushed_ms]: when the turn began, or the walk last got its own sticks back;
   none while something else steers. [tried]: how many turns at this wall;
   [last_ms]: when the last one ends or was cut short. *)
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

(* The first turn, about 1.3 s of running aside. The second and the third are
   each longer by the same: they first undo the one before. Chosen, not
   measured. *)
let away_ms = 1500.
let sides = 2

(* The longest turn, in first turns: longer would leave the way for good. *)
let longest = 3

(* A stall this long after the last turn is another wall's. The way back to the
   same wall takes about half the turn's time, at most 2.3 s, and the stall 1 s
   to be seen, or 2 s by one side of the ground alone. *)
let same_wall_ms = 6000.

(* The right side first; nothing here knows which side is open. *)
let next t ~restarted ~t_ms =
  let tried = if t_ms -. t.last_ms > same_wall_ms then 0 else t.tried in
  let deg = if tried mod sides = 0 then away_deg else -.away_deg in
  let times = min longest (1 + tried) in
  let until_ms = t_ms +. (away_ms *. float_of_int times) in
  {
    pushed_ms = Some t_ms;
    turn = Some { deg = deg +. restarted; until_ms };
    tried = tried + 1;
    last_ms = until_ms;
  }

let held_up ~since ~t_ms = function
  | Visual_stall.Moving -> false
  | Stalled _ -> t_ms -. since >= float_of_int Visual_stall.stall_ms

let over ~t_ms turn = t_ms >= turn.until_ms

let cut_short t ~t_ms =
  let last_ms =
    if Option.is_some t.turn then Float.min t_ms t.last_ms else t.last_ms
  in
  { t with pushed_ms = None; turn = None; last_ms }

let look t ~restarted ~t_ms steering verdict =
  match (steering, t.pushed_ms) with
  | Elsewhere, _ -> cut_short t ~t_ms
  | Own, None -> { t with pushed_ms = Some t_ms }
  | Own, Some since ->
      if held_up ~since ~t_ms verdict then next t ~restarted ~t_ms
      else if Option.fold ~none:false ~some:(over ~t_ms) t.turn then
        { t with turn = None; pushed_ms = Some t_ms }
      else t

let turned_deg t ~restarted =
  Option.map
    (fun turn -> Sv_rules.Goal_route.wrap (turn.deg -. restarted))
    t.turn

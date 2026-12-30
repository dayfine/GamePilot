module Legs = Sv_rules.Route_legs

(* [deg]: plus {!Sv_motion.Walk_pose.restarted} when it was made. *)
type turn = { deg : float; until_ms : float }

(* [pushed_ms]: when the turn began, or the walk or its dodge last got the
   sticks; none while something else has them. [tried]: how many turns at this
   wall; [last_ms]: when the last one ends or was cut short; [right]: it went
   right. *)
type t = {
  pushed_ms : float option;
  turn : turn option;
  tried : int;
  last_ms : float;
  right : bool;
}

type steering = Own | Dodge | Elsewhere

let start =
  { pushed_ms = None; turn = None; tried = 0; last_ms = 0.; right = true }

(* Back and aside at once: half the run goes back over ground just run, the
   rest passes a boulder. Chosen, not measured. *)
let away_deg = 120.

(* The first turn, about 1.3 s of running aside. The second and the third are
   each longer by the same, unless they go toward a side to fall from: what one
   turn did not get past needs more, and one to the other side first undoes the
   one before. Chosen, not measured. *)
let away_ms = 1500.

(* The longest turn, in first turns: longer would leave the way for good. *)
let longest = 3

(* A stall this long after the last turn is another wall's. The way back to the
   same wall takes about half the turn's time, at most 2.3 s, and the stall 1 s
   to be seen, or 2 s by one side of the ground alone. *)
let same_wall_ms = 6000.

(* With no wall on one side alone, a new wall is left to the side of the last
   turn, which most likely got the player loose. *)
let to_the_right t ~tried (beside : Legs.beside) =
  let in_turns = if tried = 0 then t.right else not t.right in
  match (beside.left, beside.right) with
  | Some Wall, Some Wall -> in_turns
  | _, Some Wall -> false
  | Some Wall, _ -> true
  | _ -> in_turns

(* Never longer than the first turn toward a side to fall from. *)
let next t (beside : Legs.beside) ~restarted ~t_ms =
  let tried = if t_ms -. t.last_ms > same_wall_ms then 0 else t.tried in
  let right = to_the_right t ~tried beside in
  let neighbour = if right then beside.right else beside.left in
  let times = if Legs.can_fall neighbour then 1 else min longest (1 + tried) in
  let until_ms = t_ms +. (away_ms *. float_of_int times) in
  let deg = if right then away_deg else -.away_deg in
  {
    pushed_ms = Some t_ms;
    turn = Some { deg = deg +. restarted; until_ms };
    tried = tried + 1;
    last_ms = until_ms;
    right;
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

let look t beside ~restarted ~t_ms steering verdict =
  match (steering, t.pushed_ms) with
  | Elsewhere, _ -> cut_short t ~t_ms
  | Dodge, Some _ when Option.is_none t.turn -> t
  | Dodge, _ -> { (cut_short t ~t_ms) with pushed_ms = Some t_ms }
  | Own, None -> { t with pushed_ms = Some t_ms }
  | Own, Some since ->
      if held_up ~since ~t_ms verdict then next t beside ~restarted ~t_ms
      else if Option.fold ~none:false ~some:(over ~t_ms) t.turn then
        { t with turn = None; pushed_ms = Some t_ms }
      else t

let same_turn a b = Option.equal ( = ) a.turn b.turn

let turned_deg t ~restarted =
  Option.map
    (fun turn -> Sv_rules.Goal_route.wrap (turn.deg -. restarted))
    t.turn

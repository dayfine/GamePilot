module Legs = Sv_rules.Route_legs

(* [deg]: plus {!Sv_motion.Walk_pose.restarted} when it was made. [aside]: the
   turn that follows a run straight back. *)
type turn = { deg : float; until_ms : float; aside : turn option }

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
   rest passes a boulder. Toward a side to fall from, use a shallower angle
   (140 deg, 40 deg off straight back) so a step aside clears a rock without
   lunging sideways off a narrow ledge. Chosen, not measured. *)
let away_deg = 120.
let fall_away_deg = 140.

(* Straight back: as far back as the first turn goes, with nothing to the side.
   Chosen, not measured. *)
let back_deg = 180.
let back_ms = 750.

(* The first turn, about 1.3 s of running aside. Toward a side to fall from,
   a shorter turn (0.6 s, about 0.5 s sideways) after backing straight up keeps
   the player from stepping off a narrow ledge beside a boulder. *)
let away_ms = 1500.
let fall_away_ms = 600.

(* The longest turn, in first turns: longer would leave the way for good. *)
let longest = 3

(* A stall this long after the last turn is another wall's. The way back to the
   same wall takes about half the turn's time, and as long as a run straight
   back before it: at most 3 s. The stall takes 1 s to be seen, or 2 s by one
   side of the ground alone. *)
let same_wall_ms = 6000.

(* Whether a leg has a wall on one side and a fall on the other: try away from
   the fall first (a wall is safe to bump; a cliff is lethal), and only step
   gently toward the fall side if still held up. *)
let wall_and_fall (beside : Legs.beside) =
  match (beside.left, beside.right) with
  | left, Some Wall when Legs.can_fall left -> Some true
  | Some Wall, right when Legs.can_fall right -> Some false
  | _ -> None

(* Whether the better side is the right one: away from a wall on one side alone
   when the other cannot fall, else away from a side to fall from. *)
let better_right (beside : Legs.beside) =
  match (beside.left, beside.right) with
  | Some Wall, Some Wall -> None
  | left, Some Wall when not (Legs.can_fall left) -> Some false
  | Some Wall, right when not (Legs.can_fall right) -> Some true
  | left, right when Legs.can_fall left <> Legs.can_fall right ->
      Some (Legs.can_fall left)
  | _ -> None

(* With neither side better, a new wall is left to the side of the last turn,
   which most likely got the player loose. Between a wall and a fall, try away
   from the fall on the first turn, then away from the wall if still held up. *)
let to_the_right t ~tried beside =
  match wall_and_fall beside with
  | Some away_from_fall ->
      if tried = 0 then away_from_fall else not away_from_fall
  | None ->
      let in_turns = if tried = 0 then t.right else not t.right in
      Option.value (better_right beside) ~default:in_turns

(* A turn to the better side that is itself held up has a rock there too: more
   of the same turn stays there. *)
let first_back t beside =
  Option.is_some t.turn
  && Option.is_some (better_right beside)
  && Option.is_none (wall_and_fall beside)

let step_duration ~tried ~short_step =
  if short_step then fall_away_ms
  else away_ms *. float_of_int (min longest (1 + tried))

(* Never longer than a short, shallow step toward a side to fall from, and back
   straight up first so the player clears the boulder over known safe ground. *)
let next t (beside : Legs.beside) ~restarted ~t_ms =
  let tried = if t_ms -. t.last_ms > same_wall_ms then 0 else t.tried in
  let right = to_the_right t ~tried beside in
  let neighbour = if right then beside.right else beside.left in
  let toward_fall = Legs.can_fall neighbour in
  let short_step = toward_fall || Option.is_some (wall_and_fall beside) in
  let back = toward_fall || first_back t beside in
  let aside_from_ms = if back then t_ms +. back_ms else t_ms in
  let until_ms = aside_from_ms +. step_duration ~tried ~short_step in
  let angle = if toward_fall then fall_away_deg else away_deg in
  let deg = (if right then angle else -.angle) +. restarted in
  let aside = { deg; until_ms; aside = None } in
  let straight_back =
    {
      deg = back_deg +. restarted;
      until_ms = aside_from_ms;
      aside = Some aside;
    }
  in
  {
    pushed_ms = Some t_ms;
    turn = Some (if back then straight_back else aside);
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

(* What follows a turn that is over: the turn aside after a run straight back,
   whatever the pictures show, else the walk. *)
let after t ~t_ms =
  match t.turn with
  | Some turn when over ~t_ms turn -> Some turn.aside
  | _ -> None

let look t beside ~restarted ~t_ms steering verdict =
  match (steering, t.pushed_ms) with
  | Elsewhere, _ -> cut_short t ~t_ms
  | Dodge, Some _ when Option.is_none t.turn -> t
  | Dodge, _ -> { (cut_short t ~t_ms) with pushed_ms = Some t_ms }
  | Own, None -> { t with pushed_ms = Some t_ms }
  | Own, Some since -> (
      let held = held_up ~since ~t_ms verdict in
      match after t ~t_ms with
      | Some (Some _ as turn) -> { t with turn; pushed_ms = Some t_ms }
      | _ when held -> next t beside ~restarted ~t_ms
      | Some None -> { t with turn = None; pushed_ms = Some t_ms }
      | None -> t)

let same_turn a b = Option.equal ( = ) a.turn b.turn

let turned_deg t ~restarted =
  Option.map
    (fun turn -> Sv_rules.Goal_route.wrap (turn.deg -. restarted))
    t.turn

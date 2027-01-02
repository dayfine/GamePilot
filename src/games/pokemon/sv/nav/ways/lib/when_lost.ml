module Legs = Sv_rules.Route_legs

(* As seen along the way he was wanted on. *)
type toward = Back | Left | Ahead | Right
type step = { toward : toward; heading : float; for_ms : float }

type t = {
  seen_ms : float;  (** the last picture's time *)
  camera : float;  (** the last picture's camera heading *)
  run_ms : float;  (** on this step of the way out, or since the start *)
  out : step list;  (** the one the player is on first; none while not lost *)
}

let start = { seen_ms = Float.neg_infinity; camera = 0.; run_ms = 0.; out = [] }

(* The distance gained tells nothing of a shorter run. *)
let lost_ms = Sv_ground_shape.Distance_gained.kept_ms
let ms_per_s = 1_000.
let seconds ms = ms /. ms_per_s

(* Of what a straight run gains: as good as standing. One slowed more mildly
   mostly comes free by himself. *)
let held_part = 0.1

(* In seconds of running. *)
let least_gained = held_part *. seconds lost_ms

(* Pictures further apart, as before and after a battle, show no running
   between them. *)
let gap_ms = 1_000.

(* Farther back than the looks after it lead toward any side again. *)
let back_ms = 5_000.

(* A second to turn there, and a second for the three pictures that make a
   landmark known. *)
let look_ms = 2_000.
let aside_deg = 90.
let right_about_deg = 180.

(* A picture shows 37 degrees to each side: the turns between show the rest. *)
let sides = [ (Left, -.aside_deg); (Ahead, 0.); (Right, aside_deg) ]

let safe_sides (beside : Legs.beside) =
  let safe (toward, _) =
    match toward with
    | Left -> not (Legs.can_fall beside.left)
    | Right -> not (Legs.can_fall beside.right)
    | Ahead | Back -> true
  in
  List.filter safe sides

(* Back away from a fall side by this angle so backing out from a wall-angled
   heading does not drift laterally into the cliff edge. *)
let back_away_deg = 15.

let back_deg (beside : Legs.beside) =
  match (Legs.can_fall beside.left, Legs.can_fall beside.right) with
  | true, false -> right_about_deg -. back_away_deg
  | false, true -> right_about_deg +. back_away_deg
  | _ -> right_about_deg

let way_out ~beside ~wanted =
  let turned deg = Sv_rules.Goal_route.wrap (wanted +. deg) in
  { toward = Back; heading = turned (back_deg beside); for_ms = back_ms }
  :: List.map
       (fun (toward, deg) -> { toward; heading = turned deg; for_ms = look_ms })
       (safe_sides beside)

let is_held (look : Way_shown.t) =
  Option.fold ~none:false ~some:(fun far -> far < least_gained) look.gained

(* The ways read are 5 degrees apart: the one he runs and two to each side. *)
let along_deg = 10.

(* In seconds of running, as far as a look runs. *)
let too_close = seconds look_ms

(* Whether the ground was seen just now to end where this step runs. *)
let is_over_an_edge (look : Way_shown.t) step =
  let ends_there (near : Way_shown.near) (w : Sv_ground_shape.Ways_ahead.way) =
    let aside =
      Sv_rules.Goal_route.wrap (near.camera +. w.turn -. step.heading)
    in
    (w.found = Drop || w.found = Edge)
    && w.at <= too_close
    && Float.abs aside <= along_deg
  in
  match look.near with
  | Some near when look.at_ms -. near.at_ms <= gap_ms ->
      List.exists (ends_there near) near.ways
  | Some _ | None -> false

let rec without_edges look = function
  | step :: next when is_over_an_edge look step -> without_edges look next
  | steps -> steps

let begins t out = { t with run_ms = 0.; out }

let on_the_way t look ~beside ~wanted =
  if t.run_ms >= lost_ms && is_held look then
    begins t (without_edges look (way_out ~beside ~wanted))
  else t

let on_the_way_out t look step next ~known =
  if known && step.toward <> Back then begins t []
  else if t.run_ms < step.for_ms && not (is_over_an_edge look step) then t
  else begins t (if known then [] else without_edges look next)

let look ?(beside = Legs.nothing_beside) t (look : Way_shown.t) ~wanted ~known =
  let gap = look.at_ms -. t.seen_ms in
  let run_ms = if gap > gap_ms then t.run_ms else t.run_ms +. gap in
  let t = { t with seen_ms = look.at_ms; camera = look.camera; run_ms } in
  match t.out with
  | [] -> on_the_way t look ~beside ~wanted
  | step :: next -> on_the_way_out t look step next ~known

let heading t = match t.out with [] -> None | step :: _ -> Some step.heading
let toward t = match t.out with [] -> Ahead | step :: _ -> step.toward
let runs_as_wanted t = toward t = Ahead

let beside t (named : Legs.beside) : Legs.beside =
  match t.out with
  | [] | { toward = Ahead; _ } :: _ -> named
  | { toward = Back; heading; _ } :: _ ->
      if Float.abs (Sv_rules.Goal_route.wrap (t.camera -. heading)) <= aside_deg
      then { left = named.right; right = named.left }
      else named
  | { toward = Left | Right; _ } :: _ -> Legs.nothing_beside

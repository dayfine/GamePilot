module Described = Sv_rules.Described_route

type look = {
  at_ms : float;
  heading : float;
  ground : Described.ground option;
  shows : string list;
}

type t = {
  legs : Described.leg list;  (** the one the player is on first *)
  before_ms : float;
      (** run with this leg's end not showing, the other ground that ended the
          leg before counted in *)
  end_ms : float;  (** run since then with its end showing all the time *)
  last_ms : float option;  (** the picture before *)
}

(* Shorter, and a patch of other ground more often ends a leg; longer, and an
   end that shows only briefly is missed. *)
let hold_ms = 1500.

(* Between two pictures further apart the player may have done anything. *)
let longest_gap_ms = 600.

(* A heading this near the one that ends the leg is no other heading. *)
let same_deg = 5.
let start legs = { legs; before_ms = 0.; end_ms = 0.; last_ms = None }

(* The leg after this one. Bare ground that ended this leg was run on long
   enough for grass to end the next, and grass for bare ground. *)
let next t (ended : Described.leg) (rest : Described.leg list) =
  let before_ms =
    match (ended.until, rest) with
    | Until_ground had, { until = Until_ground ends; _ } :: _ when had <> ends
      ->
        hold_ms
    | _ -> 0.
  in
  { (start rest) with before_ms; last_ms = t.last_ms }

let off a b = Float.abs (Sv_rules.Goal_route.wrap (a -. b))

(* What a picture says of the leg's end. *)
type sign = Shows | Shows_not | Unclear

let sign_of shows = if shows then Shows else Shows_not

(* The leg's own heading is the last one it has besides its end's. *)
let heading_sign (leg : Described.leg) ~ends heading =
  let other h = off h ends > same_deg in
  match List.find_opt other (List.rev leg.headings_deg) with
  | Some own -> sign_of (off heading ends < off heading own)
  | None -> sign_of (off heading ends <= same_deg)

let sign (leg : Described.leg) look =
  match (leg.until, look.ground) with
  | Until_ground _, None -> Unclear
  | Until_ground ends, Some ground -> sign_of (ground = ends)
  | Until_heading ends, _ -> heading_sign leg ~ends look.heading
  | (Until_landmark name | Until_sight name), _ ->
      sign_of (List.mem name look.shows)

(* A landmark may stand in the picture from the start. *)
let may_end t (leg : Described.leg) =
  match leg.until with
  | Until_ground _ | Until_heading _ -> t.before_ms >= hold_ms
  | Until_landmark _ | Until_sight _ -> true

let long_enough t (leg : Described.leg) =
  match leg.until with
  | Until_sight _ -> true
  | Until_ground _ | Until_heading _ | Until_landmark _ -> t.end_ms >= hold_ms

let watch t (leg : Described.leg) rest look ~ran_ms =
  match sign leg look with
  | Shows_not -> { t with before_ms = t.before_ms +. ran_ms; end_ms = 0. }
  | Unclear -> { t with end_ms = 0. }
  | Shows when not (may_end t leg) -> t
  | Shows ->
      let t = { t with end_ms = t.end_ms +. ran_ms } in
      if long_enough t leg then next t leg rest else t

let look t look =
  let ran_ms =
    match t.last_ms with
    | Some last -> Float.min longest_gap_ms (look.at_ms -. last)
    | None -> 0.
  in
  let t = { t with last_ms = Some look.at_ms } in
  match t.legs with [] -> t | leg :: rest -> watch t leg rest look ~ran_ms

let leg t = match t.legs with [] -> None | leg :: _ -> Some leg

module Legs = Sv_rules.Route_legs

type t = {
  legs : Legs.leg list;  (** the one the player is on first *)
  came_from : bool;  (** the ground its end comes after was run on *)
  beside : bool;  (** the landmark it passes was last seen well to its side *)
  since_ms : float option;
      (** its end has shown in every picture that tells since *)
  told_ms : float;  (** the last picture that told of its end *)
}

(* Shorter, and a patch of other ground ends a leg. *)
let hold_ms = 700.

(* Between two pictures that tell further apart anything may have shown. *)
let longest_gap_ms = 600.

(* A landmark lost nearer the picture's middle is hidden, not passed. *)
let to_the_side_deg = 15.

let start legs =
  {
    legs;
    came_from = false;
    beside = false;
    since_ms = None;
    told_ms = Float.neg_infinity;
  }

let leg t = match t.legs with [] -> None | leg :: _ -> Some leg

let is_beside (look : Way_shown.t) (side : Legs.side) sight =
  let right =
    Sv_rules.Goal_route.wrap (Way_shown.middle sight -. look.camera)
  in
  match side with
  | Right -> right >= to_the_side_deg
  | Left -> right <= -.to_the_side_deg

(* What the leg's end needs to have come before it. *)
let before t (leg : Legs.leg) (look : Way_shown.t) =
  match (leg.until, leg.toward) with
  | On_ground { after; _ }, _ ->
      let came_from =
        t.came_from || Option.is_none after || look.ground = after
      in
      { t with came_from }
  | Passed _, Some (Pass { landmark; on }) ->
      let beside =
        Way_shown.sight_of look landmark
        |> Option.fold ~none:t.beside ~some:(is_beside look on)
      in
      { t with beside }
  | (Passed _ | In_sight _ | Scene _), _ -> t

(* Whether the picture shows the leg's end; [None] when it cannot be told. *)
let shows_end t (leg : Legs.leg) (look : Way_shown.t) =
  let in_view name = Option.is_some (Way_shown.sight_of look name) in
  match leg.until with
  | On_ground { ground; _ } ->
      Option.map (fun g -> t.came_from && g = ground) look.ground
  | In_sight name ->
      (* A reader misses a landmark in some pictures. *)
      if in_view name then Some true else None
  | Passed name -> Some (t.beside && not (in_view name))
  | Scene _ -> Some false

let look t (look : Way_shown.t) =
  match t.legs with
  | [] -> t
  | leg :: rest -> (
      let t = before t leg look in
      let shown = shows_end t leg look in
      let unbroken = look.at_ms -. t.told_ms <= longest_gap_ms in
      let since_ms = if unbroken then t.since_ms else None in
      let t =
        if Option.is_none shown then t else { t with told_ms = look.at_ms }
      in
      match (shown, since_ms) with
      | None, _ -> t
      | Some false, _ -> { t with since_ms = None }
      | Some true, None -> { t with since_ms = Some look.at_ms }
      | Some true, Some since when look.at_ms -. since < hold_ms -> t
      | Some true, Some _ -> start rest)

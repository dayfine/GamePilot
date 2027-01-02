module Legs = Sv_rules.Route_legs

type passing = {
  last : Way_shown.sight option;
      (** [None] after a break: the player may be on its other side since *)
  beside : bool;  (** it was last seen well to its side *)
  was_on_side : bool;
      (** it was seen ahead or on its pass side at least once *)
  seen_ahead : bool;  (** it was seen ahead of the camera before passing *)
  seen_camera : float option;
      (** camera heading when the landmark was last seen *)
}

type t = {
  legs : Legs.leg list;  (** the one the player is on first *)
  behind : Legs.leg list;  (** the one ended last first *)
  came_from : bool;  (** the ground its end comes after was run on *)
  passing : passing option;  (** the landmark it passes, once seen *)
  since_ms : float option;
      (** its end has shown in every picture that tells since *)
  told_ms : float;  (** the last picture that told of its end *)
}

(* Shorter, and a patch of other ground ends a leg. *)
let hold_ms = 700.

(* Between two pictures that tell further apart anything may have shown. *)
let longest_gap_ms = 600.

(* A landmark lost nearer the picture's middle, with no other of its kind to be
   seen, is hidden, not passed. *)
let to_the_side_deg = 15.

(* Readings of one landmark can lie this far clear of each other. *)
let same_within_deg = 5.

(* Of the ground just ahead, once the player is off the grass. *)
let most_grass_ahead = 0.1

(* Turning the camera at least this far away from a landmark only seen on its
   pass side scrolls it off-screen without walking past it. *)
let turned_away_deg = 15.

(* From the picture's middle to its edge. *)
let half_view_deg = Sv_rules.Camera_focal.(degrees_right full_hd_width_px)

let from legs ~behind =
  {
    legs;
    behind;
    came_from = false;
    passing = None;
    since_ms = None;
    told_ms = Float.neg_infinity;
  }

let start legs = from legs ~behind:[]

(* The player came onto its end's ground from other ground, so it surely ended.
   A leg that asks for no other ground first may have begun on it. *)
let ran_onto_its_end (leg : Legs.leg) =
  match leg.until with
  | On_ground { after; _ } -> Option.is_some after
  | In_sight _ | Passed _ | Scene _ -> false

let rec back t ~by =
  match t.behind with
  | last :: behind when by > 0 && not (ran_onto_its_end last) ->
      back (from (last :: t.legs) ~behind) ~by:(by - 1)
  | _ -> from t.legs ~behind:t.behind

let leg t = match t.legs with [] -> None | leg :: _ -> Some leg

(* How far right of the picture's middle, in degrees. *)
let in_picture (look : Way_shown.t) sight =
  Sv_rules.Goal_route.wrap (Way_shown.middle sight -. look.camera)

let is_beside look (side : Legs.side) sight =
  let right = in_picture look sight in
  match side with
  | Right -> right >= to_the_side_deg
  | Left -> right <= -.to_the_side_deg

(* As the player runs past a landmark, its heading moves to its own side. So one
   that shows clear of it on the other side is another of its kind. *)
let is_another (side : Legs.side) ~(last : Way_shown.sight)
    (sight : Way_shown.sight) =
  let clear =
    match side with
    | Right -> last.left -. sight.right
    | Left -> sight.left -. last.right
  in
  Sv_rules.Goal_route.wrap clear > same_within_deg

(* The landmark it passes in this picture, if it is still to be seen. *)
let followed t side (look : Way_shown.t) name =
  let is_it sight =
    match t.passing with
    | Some { last = Some last; _ } -> not (is_another side ~last sight)
    | Some { last = None; _ } | None -> true
  in
  Option.bind (Way_shown.sight_of look name) (fun sight ->
      if is_it sight then Some sight else None)

let opposite : Legs.side -> Legs.side = function Left -> Right | Right -> Left

let next_passing prev side look sight =
  let beside = is_beside look side sight in
  let was_on_side =
    Option.fold ~none:false ~some:(fun p -> p.was_on_side) prev
    || not (is_beside look (opposite side) sight)
  in
  let seen_ahead =
    Option.fold ~none:false ~some:(fun p -> p.seen_ahead) prev
    || Float.abs (in_picture look sight) < to_the_side_deg
  in
  {
    last = Some sight;
    beside;
    was_on_side;
    seen_ahead;
    seen_camera = Some look.camera;
  }

let sees_it_pass t side look landmark =
  match followed t side look landmark with
  | None -> t
  | Some sight ->
      { t with passing = Some (next_passing t.passing side look sight) }

(* What the leg's end needs to have come before it. *)
let before t (leg : Legs.leg) (look : Way_shown.t) =
  match (leg.until, leg.toward) with
  | On_ground { after; _ }, _ ->
      let came_from =
        t.came_from || Option.is_none after || look.ground = after
      in
      { t with came_from }
  | Passed _, Some (Pass { landmark; on }) -> sees_it_pass t on look landmark
  | (Passed _ | In_sight _ | Scene _), _ -> t

(* Only a picture of where it was last seen tells that it is there no more. *)
let shows_its_place look last =
  Float.abs (in_picture look last) <= half_view_deg

(* The camera has turned to where it was last seen, and it does not show there:
   something stands before it. *)
let is_hidden look last =
  let is_ahead it = Float.abs (in_picture look it) < to_the_side_deg in
  Option.fold ~none:false ~some:is_ahead last

let turned_away (side : Legs.side) ~seen_camera (look : Way_shown.t) =
  let away =
    match side with
    | Right -> Sv_rules.Goal_route.wrap (seen_camera -. look.camera)
    | Left -> Sv_rules.Goal_route.wrap (look.camera -. seen_camera)
  in
  away >= turned_away_deg

let not_turned_away side look p =
  p.seen_ahead
  || Option.fold ~none:true
       ~some:(fun cam -> not (turned_away side ~seen_camera:cam look))
       p.seen_camera

let is_passed t side look name =
  let is_gone = Option.is_none (followed t side look name) in
  let another_shows = Option.is_some (Way_shown.sight_of look name) in
  match t.passing with
  | None -> false
  | Some p ->
      let gone_from_view =
        p.was_on_side && another_shows
        && Option.fold ~none:false ~some:(shows_its_place look) p.last
      in
      is_gone
      && (p.beside
          && not_turned_away side look p
          && not (is_hidden look p.last)
         || gone_from_view)

(* One way in so many must lead on. Rocks stand on the bank too, and leave fewer
   than half the ways open in a quarter of the pictures there. At a rock's face
   at most 5 of the 25 ways lead on. *)
let leading_on_in = 4

(* In seconds of running. *)
let least_clear_s = 1.2
let running_gained = 10.

let leads_on (w : Sv_ground_shape.Ways_ahead.way) =
  w.found = Clear && w.at >= least_clear_s

let is_unseen (w : Sv_ground_shape.Ways_ahead.way) = w.found = Unseen

let running_on_unseen (look : Way_shown.t) (near : Way_shown.near) =
  near.ways <> []
  && List.for_all is_unseen near.ways
  && Option.fold ~none:false ~some:(fun g -> g >= running_gained) look.gained

(* A rock's shaded face reads as bare ground to a player who stands against it.
   Grass still lies ahead then, or hardly any way on is clear for long: past the
   rock's side a few may be. Ground seen too long before says nothing. When all
   ways ahead are unseen while running freely on bare ground with no grass
   ahead (e.g. across a riverbed), it is still run onto. *)
let is_run_onto (look : Way_shown.t) (ground : Legs.ground) =
  match (ground, look.near) with
  | Grass, _ | Bare, None -> Some true
  | Bare, Some near when look.at_ms -. near.at_ms > longest_gap_ms -> None
  | Bare, Some near ->
      if near.grass > most_grass_ahead then Some false
      else if
        leading_on_in * List.length (List.filter leads_on near.ways)
        > List.length near.ways
        || running_on_unseen look near
      then Some true
      else None

(* Whether the picture shows the leg's end; [None] when it cannot be told. *)
let shows_end t (leg : Legs.leg) (look : Way_shown.t) =
  match (leg.until, leg.toward) with
  | On_ground { ground; _ }, _ ->
      Option.bind look.ground (fun g ->
          if t.came_from && g = ground then is_run_onto look ground
          else Some false)
  | In_sight name, _ ->
      (* A reader misses a landmark in some pictures. *)
      Option.map (fun _ -> true) (Way_shown.sight_of look name)
  | Passed name, Some (Pass { on; _ }) -> Some (is_passed t on look name)
  | (Passed _ | Scene _), _ -> Some false

(* A battle may have moved the player. *)
let set_down t =
  let anywhere passing = { passing with last = None; seen_camera = None } in
  { t with passing = Option.map anywhere t.passing }

let look t (look : Way_shown.t) =
  match t.legs with
  | [] -> t
  | leg :: rest -> (
      let unbroken = look.at_ms -. t.told_ms <= longest_gap_ms in
      let t = before (if unbroken then t else set_down t) leg look in
      let shown = shows_end t leg look in
      let since_ms = if unbroken then t.since_ms else None in
      let t =
        if Option.is_none shown then t else { t with told_ms = look.at_ms }
      in
      match (shown, since_ms) with
      | None, _ -> t
      | Some false, _ -> { t with since_ms = None }
      | Some true, None -> { t with since_ms = Some look.at_ms }
      | Some true, Some since when look.at_ms -. since < hold_ms -> t
      | Some true, Some _ -> from rest ~behind:(leg :: t.behind))

let passed_camera t = Option.bind t.passing (fun p -> p.seen_camera)

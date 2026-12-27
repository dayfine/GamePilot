module Route = Sv_rules.Goal_route

type reading = { place : Sv_motion.Goal_walk.pose; hit : Wire.Camera_place.hit }
type clear = { points : int; rival_share : float; sd : float; angle_sd : float }
type near = { apart : float; turned : float }

let clear = { points = 25; rival_share = 0.6; sd = 0.25; angle_sd = 1.5 }
let as_expected = { apart = 0.7; turned = 6. }
let maps_agree = { apart = 0.5; turned = as_expected.turned }

type expected =
  | Walking of Sv_motion.Goal_walk.pose
  | Lost of Sv_motion.Goal_walk.pose option

type unread = Few_clear_maps | Maps_disagree

type verdict =
  | Believed of Sv_motion.Goal_walk.pose
  | Unexpected of Sv_motion.Goal_walk.pose
  | Unconfirmed of Sv_motion.Goal_walk.pose
  | Unread of unread

(* The rival counts first matches, so it is held against those, not against the
   points found later. *)
let is_clear { hit; _ } =
  hit.inliers >= clear.points
  && float_of_int hit.rival <= clear.rival_share *. float_of_int hit.matched
  && Float.max hit.sd.x hit.sd.z <= clear.sd
  && Float.max hit.sd.yaw hit.sd.tilt <= clear.angle_sd

let point (p : Sv_motion.Goal_walk.pose) : Route.point = { x = p.x; y = p.y }

let is_near (near : near) (a : Sv_motion.Goal_walk.pose)
    (b : Sv_motion.Goal_walk.pose) =
  Route.distance (point a) (point b) <= near.apart
  && Float.abs (Route.wrap (a.heading -. b.heading)) <= near.turned

let median values =
  let sorted = List.sort Float.compare values in
  let n = List.length sorted in
  let middle = List.filteri (fun i _ -> i = (n - 1) / 2 || i = n / 2) sorted in
  List.fold_left ( +. ) 0. middle /. float_of_int (List.length middle)

(* Headings are taken as turns from one of them, so 179 and -179 meet at 180. *)
let middle (around : Sv_motion.Goal_walk.pose)
    (group : Sv_motion.Goal_walk.pose list) : Sv_motion.Goal_walk.pose =
  let of_each part = median (List.map part group) in
  {
    x = of_each (fun p -> p.x);
    y = of_each (fun p -> p.y);
    heading =
      Route.wrap
        (around.heading
        +. of_each (fun p -> Route.wrap (p.heading -. around.heading)));
  }

(* The largest group of maps that agree, unless one as large is elsewhere. *)
let agreed places =
  let group around =
    match List.filter (is_near maps_agree around) places with
    | _ :: _ :: _ as near -> Some (List.length near, middle around near)
    | _ -> None
  in
  let groups = List.filter_map group places in
  let most = List.fold_left (fun most (n, _) -> max most n) 0 groups in
  match List.filter (fun (n, _) -> n = most) groups with
  | (_, place) :: rest
    when List.for_all (fun (_, other) -> is_near maps_agree place other) rest ->
      Some place
  | _ -> None

let against expected place =
  match expected with
  | Walking due ->
      if is_near as_expected due place then Believed place else Unexpected place
  | Lost (Some before) when is_near as_expected before place -> Believed place
  | Lost _ -> Unconfirmed place

let judge expected readings =
  match List.filter is_clear readings with
  | [] | [ _ ] -> Unread Few_clear_maps
  | clear -> (
      match agreed (List.map (fun r -> r.place) clear) with
      | Some place -> against expected place
      | None -> Unread Maps_disagree)

module Route = Sv_rules.Goal_route

type reading = { place : Sv_motion.Goal_walk.pose; hit : Wire.Camera_place.hit }
type clear = { points : int; rival_share : float; sd : float; angle_sd : float }
type near = { apart : float; turned : float }

let clear = { points = 25; rival_share = 0.6; sd = 0.25; angle_sd = 1.5 }

(* So many maps that agree on a place, with so many points each, give it. *)
type agreeing = { least_points : int; maps : int }

let clear_maps = { least_points = clear.points; maps = 2 }

(* Maps made with another tilt than the camera's find few points and are right
   all the same. On recorded walks no three agreed on a wrong place, but pairs of
   them did. *)
let faint_maps = { least_points = 15; maps = 3 }
let as_expected = { apart = 0.7; turned = 6. }
let maps_agree = { apart = 0.5; turned = as_expected.turned }

type unread = Few_clear_maps | Maps_disagree

(* The rival counts first matches, so it is held against those, not against the
   points found later. *)
let is_clear ~least_points { hit; _ } =
  hit.inliers >= least_points
  && float_of_int hit.rival <= clear.rival_share *. float_of_int hit.matched
  && Float.max hit.sd.x hit.sd.z <= clear.sd
  && Float.max hit.sd.yaw hit.sd.tilt <= clear.angle_sd

let point (p : Sv_motion.Goal_walk.pose) : Route.point = { x = p.x; y = p.y }
let apart a b = Route.distance (point a) (point b)

let is_near (near : near) (a : Sv_motion.Goal_walk.pose)
    (b : Sv_motion.Goal_walk.pose) =
  apart a b <= near.apart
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
let agreed ~least places =
  let group around =
    let near = List.filter (is_near maps_agree around) places in
    let count = List.length near in
    if count >= least then Some (count, middle around near) else None
  in
  let groups = List.filter_map group places in
  let most = List.fold_left (fun most (n, _) -> max most n) 0 groups in
  match List.filter (fun (n, _) -> n = most) groups with
  | (_, place) :: rest
    when List.for_all (fun (_, other) -> is_near maps_agree place other) rest ->
      Some place
  | _ -> None

(* With enough points each, and enough of them. *)
let enough readings { least_points; maps } =
  let clear = List.filter (is_clear ~least_points) readings in
  if List.length clear >= maps then Some clear else None

let kinds = [ clear_maps; faint_maps ]

let tilt readings =
  List.find_map (enough readings) kinds
  |> Option.map (fun clear ->
         median (List.map (fun r -> r.hit.camera.tilt) clear))

let agreed_by readings kind =
  Option.bind (enough readings kind) (fun clear ->
      agreed ~least:kind.maps (List.map (fun r -> r.place) clear))

let judge readings =
  match List.find_map (agreed_by readings) kinds with
  | Some place -> Ok place
  | None ->
      Error
        (if Option.is_none (enough readings clear_maps) then Few_clear_maps
         else Maps_disagree)

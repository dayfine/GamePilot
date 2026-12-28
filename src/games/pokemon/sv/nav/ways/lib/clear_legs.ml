module Route = Sv_rules.Goal_route
module Path = Planned_path

type area = { ground : Ground_room.ground; line : Route.point list }

type rooms = {
  enough : float;  (** straight legs with so much are taken as they are *)
  off_drops : float;  (** the cells of a way round keep so much from a drop *)
  aside_off_drops : float;
      (** and one run aside of the camera, or as much as there is at the start
      *)
  as_near : float;  (** so much nearer is as near *)
}

let rooms =
  { enough = 0.45; off_drops = 0.8; aside_off_drops = 0.7; as_near = 0.02 }

(* In seconds of running: a way without any room, and one on which the player
   runs aside of where the camera looks. *)
type costs = { no_room : float; aside : float }

let extra = { no_room = 10.; aside = 1. }
let ms_per_s = 1000.

(* Room to a drop is worth a way round so many seconds longer, no more. *)
let longer_off_drops = 6.

type tried = { path : Path.t; room : float; costs : float }

(* A run is looked at for its first seconds only, its path to the end. *)
let crosses ground ({ from; points; _ } : Path.t) (run : Path.run) =
  Ground_room.crosses_along ground run.places
  || Ground_room.crosses_along ground ({ x = from.x; y = from.y } :: points)

(* None for a way over a wall or a drop. *)
let tried area path (run : Path.run) =
  let room = Ground_room.along area.ground run.places in
  let short = Float.max 0. (rooms.enough -. room) /. rooms.enough in
  let run_s = float_of_int run.lasts_ms /. ms_per_s in
  let aside = if path.Path.camera = Follows then extra.aside else 0. in
  if crosses area.ground path run then None
  else Some { path; room; costs = (extra.no_room *. short) +. run_s +. aside }

let path camera from points : Path.t =
  { from; points; camera; ending = Last_point }

let rec straight area ~runs from = function
  | [] -> None
  | _ :: further as places -> (
      let path = path Turns from places in
      match runs path with
      | Some run -> tried area path run
      | None -> straight area ~runs from further)

let least by = function
  | [] -> None
  | first :: rest ->
      Some (List.fold_left (fun a b -> if by b < by a then b else a) first rest)

let ways_round area (from : Route.point) places =
  let ways off_drops =
    Ways_round.from area.ground ~line:area.line ~off_drops from places
  in
  let shortest = ways 0. in
  if Ground_room.is_open (Ground_room.drops area.ground) then shortest
  else
    let length way = Ways_round.length (from :: way) in
    let least = List.fold_left (fun a w -> Float.min a (length w)) infinity in
    let longest = least shortest +. longer_off_drops in
    shortest
    @ List.filter (fun way -> length way <= longest) (ways rooms.off_drops)

let round area ~(runs : Path.runs) (pose : Sv_motion.Goal_walk.pose) places =
  let here : Route.point = { x = pose.x; y = pose.y } in
  let ways = ways_round area here places in
  let drops = Ground_room.drops area.ground in
  let off_drops (run : Path.run) =
    Ground_room.along drops run.places
    >= Float.min rooms.aside_off_drops
         (Ground_room.at drops here -. rooms.as_near)
  in
  let along camera may way =
    let path = path camera pose way in
    match runs path with
    | Some run when may run -> tried area path run
    | Some _ | None -> None
  in
  List.filter_map (along Turns (fun _ -> true)) ways
  @ List.filter_map (along Follows off_drops) ways

let best ways =
  match List.filter (fun t -> t.room >= Ground_room.touches) ways with
  | [] -> least (fun t -> -.t.room) ways
  | free -> least (fun t -> t.costs) free

let through area ~runs pose places =
  match straight area ~runs pose places with
  | Some { path; room; _ } when room >= rooms.enough -> Some path
  | direct ->
      Option.to_list direct @ round area ~runs pose places
      |> best
      |> Option.map (fun t -> t.path)

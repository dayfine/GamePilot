module Route = Sv_rules.Goal_route
module Walk = Sv_rules.Walk_args

type area = { ground : Ground_room.ground; line : Route.point list }

let rec straight ~before pose = function
  | [] -> None
  | _ :: further as places -> (
      match Walk_aim.through ~before pose places with
      | Ok moves -> Some moves
      | Error _ -> straight ~before pose further)

type rooms = {
  enough : float;  (** straight legs with so much are taken as they are *)
  off_drops : float;  (** the cells of a way round keep so much from a drop *)
  aside_off_drops : float;
      (** and the stick aimed aside, or as much as there is at the start *)
  as_near : float;  (** so much nearer is as near *)
}

let rooms =
  { enough = 0.45; off_drops = 0.8; aside_off_drops = 0.7; as_near = 0.02 }

(* In seconds of running: a way without any room, and one on which the player
   runs aside of where the camera looks. *)
type costs = { no_room : float; aside : float }

let extra = { no_room = 10.; aside = 1. }
let ms_per_s = 1000.

type tried = { moves : Walk.stick_move list; room : float; costs : float }

let tried area ~before ?(aside = 0.) pose moves =
  let room = Ground_room.along area.ground ~before pose moves in
  let short = Float.max 0. (rooms.enough -. room) /. rooms.enough in
  let ms =
    List.fold_left (fun ms (m : Walk.stick_move) -> ms + m.hold_ms) 0 moves
  in
  let run_s = float_of_int ms /. ms_per_s in
  { moves; room; costs = (extra.no_room *. short) +. run_s +. aside }

let least by = function
  | [] -> None
  | first :: rest ->
      Some (List.fold_left (fun a b -> if by b < by a then b else a) first rest)

let round area ~before (pose : Goal_walk.pose) places =
  let from off_drops =
    Ways_round.from area.ground ~line:area.line ~off_drops
      { x = pose.x; y = pose.y } places
  in
  let ways =
    if Ground_room.is_open (Ground_room.drops area.ground) then from 0.
    else from 0. @ from rooms.off_drops
  in
  let drops = Ground_room.drops area.ground in
  let off_drops moves =
    let own = Ground_room.at drops { x = pose.x; y = pose.y } in
    Ground_room.along drops ~before pose moves
    >= Float.min rooms.aside_off_drops (own -. rooms.as_near)
  in
  let on_the_run way =
    Walk_aim.through ~before pose way
    |> Result.to_option
    |> Option.map (tried area ~before pose)
  and aimed way =
    match Aimed_legs.through ~before pose way with
    | [] -> None
    | moves when off_drops moves ->
        Some (tried area ~before ~aside:extra.aside pose moves)
    | _ -> None
  in
  List.filter_map on_the_run ways @ List.filter_map aimed ways

let best ways =
  match List.filter (fun t -> t.room >= Ground_room.touches) ways with
  | [] -> least (fun t -> -.t.room) ways
  | free -> least (fun t -> t.costs) free

let through area ~before pose places =
  let direct =
    straight ~before pose places |> Option.map (tried area ~before pose)
  in
  match direct with
  | Some { moves; room; _ } when room >= rooms.enough -> Some moves
  | direct ->
      Option.to_list direct @ round area ~before pose places
      |> best
      |> Option.map (fun t -> t.moves)

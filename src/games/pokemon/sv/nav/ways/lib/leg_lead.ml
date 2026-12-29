module Legs = Sv_rules.Route_legs

let wrap = Sv_rules.Goal_route.wrap

type source = Landmark | Beside of Legs.side
type lead = { source : source; heading : float; at_ms : float }

(* How the player ran before, and the side to turn to. *)
type turn = { came : float; side : Legs.side }

(* Half round, for a landmark that may be anywhere on the side turned to. *)
type search = {
  to_side : turn;
  square : float;  (** where to turn if nothing leads from there *)
  looked_ms : float;  (** with the camera on that side *)
}

type t = {
  leg : Legs.leg;
  turning : turn option;  (** on the way round to the leg's side *)
  search : search option;  (** [None] once something leads *)
  seen_ms : float;  (** the last picture's time *)
  recent : lead list;  (** newest first *)
  heading : float;
}

(* Long enough for the right readings to outnumber those of a gap in a wall. *)
let recent_ms = 1000.

(* The middle one of three is right with one of them wrong. *)
let least_readings = 3

(* The ends of what is beside the way are read about this far off. *)
let near_enough_deg = 10.
let side_deg = 90.

(* A picture shows 37 degrees to each side: from here, nearly all between ahead
   and square to the side. Past [turned_deg] by the 5 degrees a camera may stop
   short. *)
let search_deg = 50.

(* A landmark that is there is read within this time. *)
let search_ms = 3_000.

(* Pictures further apart, as before and after a battle, show no one stretch of
   looking. *)
let gap_ms = 1_000.

(* From here on the picture shows only what is on the side turned to. *)
let turned_deg = 45.

(* The same angle to this side, in degrees to the right. *)
let to_the (side : Legs.side) deg =
  match side with Right -> deg | Left -> -.deg

let start (leg : Legs.leg) ~came =
  let turned deg = wrap (came +. deg) in
  let heading, turning, search =
    match (leg.go, leg.toward) with
    | Ahead, _ -> (came, None, None)
    | To_the side, None ->
        (turned (to_the side side_deg), Some { came; side }, None)
    | To_the side, Some _ ->
        let square = turned (to_the side side_deg) in
        let to_side = { came; side } in
        ( turned (to_the side search_deg),
          Some to_side,
          Some { to_side; square; looked_ms = 0. } )
  in
  {
    leg;
    turning;
    search;
    seen_ms = Float.neg_infinity;
    recent = [];
    heading = wrap heading;
  }

let landmark (leg : Legs.leg) look =
  let ( let* ) = Option.bind in
  let* toward = leg.toward in
  match toward with
  | To name -> Option.map Way_shown.middle (Way_shown.sight_of look name)
  | Pass { landmark; on = Right } ->
      Option.map
        (fun (s : Way_shown.sight) -> s.left)
        (Way_shown.sight_of look landmark)
  | Pass { landmark; on = Left } ->
      Option.map
        (fun (s : Way_shown.sight) -> s.right)
        (Way_shown.sight_of look landmark)

(* Where the way beside this neighbour leads. *)
let beside (leg : Legs.leg) (look : Way_shown.t) (side : Legs.side) =
  let neighbour, wall =
    match side with
    | Left -> (leg.beside.left, look.walls.on_left)
    | Right -> (leg.beside.right, look.walls.on_right)
  in
  match (neighbour, leg.until) with
  | Some Wall, _ -> wall
  (* Only a leg that ends on bare ground runs down to the river. *)
  | Some River, On_ground { ground = Bare; _ } -> look.riverbed
  | (Some (River | Drop | Fence) | None), _ -> None

let leads t (look : Way_shown.t) =
  let of_side side = (Beside side, beside t.leg look side) in
  let sides =
    if Option.is_some t.turning then [] else [ of_side Left; of_side Right ]
  in
  (Landmark, landmark t.leg look) :: sides
  |> List.filter_map (fun (source, heading) ->
         Option.map
           (fun heading -> { source; heading; at_ms = look.at_ms })
           heading)

(* The middle one of these headings, wherever the circle is cut. *)
let median = function
  | [] -> None
  | first :: _ as headings ->
      let off = List.map (fun h -> wrap (h -. first)) headings in
      let sorted = List.sort Float.compare off in
      List.nth_opt sorted (List.length sorted / 2)
      |> Option.map (fun off -> wrap (first +. off))

let led_by recent source =
  let of_it = List.filter (fun (l : lead) -> l.source = source) recent in
  if List.length of_it < least_readings then None
  else median (List.map (fun (l : lead) -> l.heading) of_it)

(* Between what is on the two sides, or by the one side that shows. *)
let led_between recent =
  match (led_by recent (Beside Left), led_by recent (Beside Right)) with
  | Some left, Some right -> Some (Way_shown.halfway left right)
  | Some heading, None | None, Some heading -> Some heading
  | None, None -> None

(* A camera turned to the other side has all of the turn before it. *)
let still_turning (look : Way_shown.t) { came; side } =
  to_the side (wrap (look.camera -. came)) < turned_deg

let searched t (look : Way_shown.t) search =
  let since_ms = look.at_ms -. t.seen_ms in
  let looks_there = not (still_turning look search.to_side) in
  if looks_there && since_ms <= gap_ms then
    { search with looked_ms = search.looked_ms +. since_ms }
  else search

(* With nothing that leads. *)
let led_by_nothing t =
  match t.search with
  | Some { square; looked_ms; _ } when looked_ms >= search_ms -> square
  | Some _ | None -> t.heading

let look t (look : Way_shown.t) =
  let search = Option.map (searched t look) t.search in
  let turning =
    match t.turning with
    | Some turn when still_turning look turn -> Some turn
    | Some _ | None -> None
  in
  let t = { t with turning; search; seen_ms = look.at_ms } in
  let fresh l = look.at_ms -. l.at_ms <= recent_ms in
  let recent = leads t look @ List.filter fresh t.recent in
  let is_ahead heading =
    Float.abs (wrap (heading -. look.camera)) <= near_enough_deg
  in
  match (led_by recent Landmark, led_between recent) with
  | Some heading, _ -> { t with recent; heading; search = None }
  | None, None -> { t with recent; heading = led_by_nothing t }
  | None, Some heading ->
      let heading = if is_ahead heading then look.camera else heading in
      { t with recent; heading; search = None }

let heading t = t.heading

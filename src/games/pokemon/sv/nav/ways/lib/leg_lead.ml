module Legs = Sv_rules.Route_legs

let wrap = Sv_rules.Goal_route.wrap

type source = Landmark | Beside of Legs.side
type lead = { source : source; heading : float; at_ms : float }

(* How the player ran before, and the side to turn to. *)
type turn = { came : float; side : Legs.side }

type t = {
  leg : Legs.leg;
  turning : turn option;  (** on the way round to the leg's side *)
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

(* From here on the picture shows only what is on the side turned to. *)
let turned_deg = 45.

(* The same angle to this side, in degrees to the right. *)
let to_the (side : Legs.side) deg =
  match side with Right -> deg | Left -> -.deg

let start (leg : Legs.leg) ~came =
  let turned, turning =
    match leg.go with
    | Ahead -> (0., None)
    | To_the side -> (to_the side side_deg, Some { came; side })
  in
  { leg; turning; recent = []; heading = wrap (came +. turned) }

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

let look t (look : Way_shown.t) =
  let turning =
    match t.turning with
    | Some turn when still_turning look turn -> Some turn
    | Some _ | None -> None
  in
  let t = { t with turning } in
  let fresh l = look.at_ms -. l.at_ms <= recent_ms in
  let recent = leads t look @ List.filter fresh t.recent in
  let is_ahead heading =
    Float.abs (wrap (heading -. look.camera)) <= near_enough_deg
  in
  let heading =
    match (led_by recent Landmark, led_between recent) with
    | Some heading, _ -> heading
    | None, None -> t.heading
    | None, Some heading when is_ahead heading -> look.camera
    | None, Some heading -> heading
  in
  { t with recent; heading }

let heading t = t.heading

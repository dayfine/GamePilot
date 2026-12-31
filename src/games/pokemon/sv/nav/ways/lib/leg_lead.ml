module Legs = Sv_rules.Route_legs

let wrap = Sv_rules.Goal_route.wrap

type source = Landmark | Beside of Legs.side
type lead = { source : source; heading : float; at_ms : float }

type turn =
  | Round of { came : float; side : Legs.side; by_deg : float }
      (** how the player ran before, the side, and how far round shows it *)
  | Toward of { heading : float; within_deg : float }
      (** what was seen before the leg began *)

(* Looking for a landmark: one heading after the other, then on another way. *)
type search = {
  looks : float list;  (** the one the player runs at first *)
  looked_ms : float;  (** with the camera there *)
  then_to : float;
  then_in_vain : bool;  (** whether it was, once it ends *)
}

(* Where the landmark led last. *)
type last_lead = {
  toward : float;
  on : Legs.side;  (** of the picture's middle *)
  gone_by : bool;  (** to be passed, and led straight on or on its own side *)
}

type t = {
  leg : Legs.leg;
  turning : turn option;  (** on the way round to where the leg leads *)
  search : search option;
  seen_ms : float;  (** the last picture's time *)
  recent : lead list;  (** newest first *)
  last_lead : last_lead option;  (** [None] until its landmark leads *)
  unled_ms : float;  (** of pictures since the count last began *)
  in_vain : bool;  (** once the search for one that never led ends *)
  heading : float;
  river_led : float option;
      (** the heading when the river beside the way last showed its way *)
}

(* Long enough for the right readings to outnumber those of a gap in a wall. *)
let recent_ms = 1000.

(* The middle one of three is right with one of them wrong. *)
let least_readings = 3

(* The ends of what is beside the way are read about this far off. *)
let near_enough_deg = 10.
let side_deg = 90.

(* A river read further to the side than this may be cut off by the picture's
   edge: the middle of what shows is then not where it runs. *)
let cut_off_deg = 25.

(* A picture shows 37 degrees to each side: from here, nearly all between ahead
   and square to the side. Past [turned_deg] by the 5 degrees a camera may stop
   short. *)
let search_deg = 50.

(* Every second of it takes the run most of a second to the side. *)
let search_ms = 3_000.

(* Pictures further apart, as before and after a battle, show no one stretch of
   looking. *)
let gap_ms = 1_000.

(* The huts go unread for up to 6.5 s on recorded walks that run straight to
   them. *)
let lost_ms = 10_000.

(* From here on the picture shows only what is on the side turned to. *)
let turned_deg = 45.

(* The same angle to this side, in degrees to the right. *)
let to_the (side : Legs.side) deg =
  match side with Right -> deg | Left -> -.deg

let setting_off (leg : Legs.leg) ~came =
  let turned side deg = wrap (came +. to_the side deg) in
  let turning =
    match leg.go with
    | Ahead -> None
    | To_the side -> Some (Round { came; side; by_deg = turned_deg })
  in
  let heading, search =
    match (leg.go, leg.toward) with
    | Ahead, _ -> (came, None)
    | To_the side, None -> (turned side side_deg, None)
    | To_the side, Some _ ->
        let half_round = turned side search_deg in
        let then_to = turned side side_deg in
        let looks = [ half_round ] in
        ( half_round,
          Some { looks; looked_ms = 0.; then_to; then_in_vain = false } )
  in
  {
    leg;
    turning;
    search;
    seen_ms = Float.neg_infinity;
    recent = [];
    last_lead = None;
    unled_ms = 0.;
    in_vain = false;
    heading = wrap heading;
    river_led = None;
  }

(* Seen before the leg began: it turns there, not to its side, and does not look
   round. *)
let start ?seen leg ~came =
  let t = setting_off leg ~came in
  match seen with
  | None -> t
  | Some toward ->
      let off = wrap (toward -. came) in
      let on : Legs.side = if off < 0. then Left else Right in
      let within_deg =
        Float.max near_enough_deg (Float.abs off -. turned_deg)
      in
      let turning = Some (Toward { heading = toward; within_deg }) in
      let last_lead = Some { toward; on; gone_by = false } in
      { t with turning; search = None; heading = toward; last_lead }

(* Where the way beside this neighbour leads. *)
let beside (leg : Legs.leg) (look : Way_shown.t) (side : Legs.side) =
  match (Legs.led_from leg side, side) with
  | Some Wall, Left -> look.walls.on_left
  | Some Wall, Right -> look.walls.on_right
  | Some River, _ -> look.riverbed
  | (Some (Drop | Fence) | None), _ -> None

let leads t (look : Way_shown.t) =
  let of_side side = (Beside side, beside t.leg look side) in
  let sides =
    if Option.is_some t.turning then [] else [ of_side Left; of_side Right ]
  in
  (Landmark, Landmark_lead.in_picture t.leg look) :: sides
  |> List.filter_map (fun (source, heading) ->
         Option.map
           (fun heading -> { source; heading; at_ms = look.at_ms })
           heading)

let led_by recent source =
  let of_it = List.filter (fun (l : lead) -> l.source = source) recent in
  if List.length of_it < least_readings then None
  else Landmark_lead.middle (List.map (fun (l : lead) -> l.heading) of_it)

(* A wall over 10 degrees past the river's last lead that would turn the walk
   further. One that turns it back, or is just short of the camera, leads. *)
let draws_from_river t side heading =
  let beyond from = to_the side (wrap (heading -. from)) in
  let far led = beyond led > near_enough_deg in
  Legs.led_from t.leg side = Some Wall
  && beyond t.heading > 0.
  && Option.fold ~none:false ~some:far t.river_led

(* Between what is on the two sides, or by the one side that shows. *)
let led_between t recent =
  let alone side heading =
    if draws_from_river t side heading then None else Some heading
  in
  match (led_by recent (Beside Left), led_by recent (Beside Right)) with
  | Some left, Some right -> Some (Way_shown.halfway left right)
  | Some heading, None -> alone Left heading
  | None, Some heading -> alone Right heading
  | None, None -> None

let is_by_river (leg : Legs.leg) (l : lead) =
  match l.source with
  | Beside side -> Legs.led_from leg side = Some River
  | Landmark -> false

let has_river_shown (leg : Legs.leg) recent =
  let by side =
    Legs.led_from leg side = Some River
    && Option.is_some (led_by recent (Beside side))
  in
  by Left || by Right

(* A camera turned to the other side has all of the turn before it. One on its
   way to what was seen may be far behind how the player was told to run. *)
let still_turning (look : Way_shown.t) = function
  | Round { came; side; by_deg } ->
      to_the side (wrap (look.camera -. came)) < by_deg
  | Toward { heading; within_deg } ->
      Float.abs (wrap (look.camera -. heading)) > within_deg

(* How long the player looked on for since the picture before. *)
let looked_ms t (look : Way_shown.t) =
  let since_ms = look.at_ms -. t.seen_ms in
  if since_ms <= gap_ms then since_ms else 0.

let is_ahead (look : Way_shown.t) heading =
  Float.abs (wrap (heading -. look.camera)) <= near_enough_deg

(* With the camera on the walk's heading, a river at the edge is still turned to. *)
let is_cut_off t (look : Way_shown.t) (l : lead) =
  is_by_river t.leg l
  && Float.abs (wrap (l.heading -. look.camera)) > cut_off_deg
  && not (is_ahead look t.heading)

let other : Legs.side -> Legs.side = function Left -> Right | Right -> Left

(* A landmark to be passed leads by its open side: that lies ahead, or to the
   side the landmark is on, when it is gone by. *)
let last_lead (leg : Legs.leg) (look : Way_shown.t) toward =
  let off = wrap (toward -. look.camera) in
  let gone_by =
    match leg.toward with
    | Some (Pass { on; _ }) -> to_the on off >= -.near_enough_deg
    | Some (To _) | None -> false
  in
  { toward; on = (if off < 0. then Left else Right); gone_by }

(* One that never led is looked for as if it had, where the leg leads. *)
let lost t =
  match (t.leg.toward, t.last_lead, t.leg.go) with
  | None, _, _ | Some _, Some { gone_by = true; _ }, _ -> None
  | Some _, Some last, _ -> Some last
  | Some _, None, To_the on -> Some { toward = t.heading; on; gone_by = false }
  | Some _, None, Ahead ->
      Some { toward = t.heading; on = Right; gone_by = false }

let begun t { toward; on; _ } =
  let look side = wrap (toward +. to_the side search_deg) in
  let search =
    {
      looks = [ look on; look (other on) ];
      looked_ms = 0.;
      then_to = toward;
      then_in_vain = Option.is_none t.last_lead;
    }
  in
  { t with search = Some search; heading = look on }

let searched t (look : Way_shown.t) search =
  let there = is_ahead look t.heading in
  let ms = if there then looked_ms t look else 0. in
  let looked_ms = search.looked_ms +. ms in
  match search.looks with
  | _ when looked_ms < search_ms ->
      { t with search = Some { search with looked_ms } }
  | _ :: (next :: _ as looks) ->
      let search = { search with looks; looked_ms = 0. } in
      { t with search = Some search; heading = next }
  | _ ->
      {
        t with
        search = None;
        unled_ms = 0.;
        in_vain = search.then_in_vain;
        heading = search.then_to;
      }

(* Read where it led last, if too seldom to lead. *)
let still_there t look =
  match (Landmark_lead.in_picture t.leg look, t.last_lead) with
  | Some at, Some { toward; _ } ->
      Float.abs (wrap (at -. toward)) <= near_enough_deg
  | Some _, None | None, _ -> false

let led_by_nothing t (look : Way_shown.t) =
  match t.search with
  | Some search -> searched t look search
  | None when still_there t look -> { t with unled_ms = 0. }
  | None -> (
      let t = { t with unled_ms = t.unled_ms +. looked_ms t look } in
      match lost t with
      | Some last when t.unled_ms >= lost_ms -> begun t last
      | Some _ | None -> t)

let led t heading =
  { t with heading; search = None; unled_ms = 0.; in_vain = false }

let look t (look : Way_shown.t) =
  let turning =
    Option.bind t.turning (fun turn ->
        if still_turning look turn then Some turn else None)
  in
  let t = { t with turning } in
  let fresh l = look.at_ms -. l.at_ms <= recent_ms in
  let leads = List.filter (fun l -> not (is_cut_off t look l)) (leads t look) in
  let recent = leads @ List.filter fresh t.recent in
  let t =
    match (led_by recent Landmark, led_between t recent) with
    | Some heading, _ ->
        let last_lead = Some (last_lead t.leg look heading) in
        { (led t heading) with last_lead }
    | None, Some heading ->
        led t (if is_ahead look heading then look.camera else heading)
    | None, None -> led_by_nothing t look
  in
  let river_led =
    if has_river_shown t.leg recent then Some t.heading else t.river_led
  in
  { t with recent; seen_ms = look.at_ms; river_led }

let heading t = t.heading
let in_vain t = t.in_vain
let is_turning t = Option.is_some t.turning

let leads_alone t =
  is_turning t || Option.is_some t.search
  || Option.is_some (led_by t.recent Landmark)

module Legs = Sv_rules.Route_legs

let wrap = Sv_rules.Goal_route.wrap

type t = {
  shown : Way_shown.t list;  (** newest first *)
  wall : Wall_beside.t;
  along : float option;  (** the way by the sides alone *)
  heading : float option;
  open_since_ms : float option;  (** while the river leads *)
  has_opened : bool;  (** on this leg, for good *)
}

let start =
  {
    shown = [];
    wall = Wall_beside.start;
    along = None;
    heading = None;
    open_since_ms = None;
    has_opened = false;
  }

(* Measured on 86 simulated walks at the bend to the river: one picture's open
   ground is within 15 degrees of the way for 46 of 100, 3 s of them for 57. *)
let remembered_ms = 3_000.

(* The river is out of view for longer, behind rocks and with the camera
   turned. A guess: on the recorded walks 3 s and 8 s grade the same. *)
let river_ms = 8_000.

(* The middle one of three is right with one of them wrong. *)
let least_readings = 3

(* Measured on the same walks: on the slope the mountain's and the river's
   headings lie about 16 degrees apart, at the bend about 34. *)
let opens_deg = 30.

(* Measured on 32 simulated walks: before the bend the mountain is missed for
   2.9 s at most, so what is not read for longer has ended. *)
let opened_ms = 3_000.
let newest_ms t = match t.shown with [] -> 0. | s :: _ -> s.at_ms

let within t ms =
  let newest = newest_ms t in
  List.filter (fun (s : Way_shown.t) -> newest -. s.at_ms <= ms) t.shown

let look t (look : Way_shown.t) =
  let t = { t with shown = look :: t.shown } in
  { t with shown = within t river_ms; wall = Wall_beside.look t.wall look }

let begin_leg t =
  {
    t with
    along = None;
    heading = None;
    open_since_ms = None;
    has_opened = false;
  }

let turning t =
  let without (s : Way_shown.t) =
    { s with walls = { on_left = None; on_right = None }; riverbed = None }
  in
  { t with shown = List.map without t.shown }

let leave t = { t with along = None; heading = None }
let heading t = t.heading

(* What the side is, and its heading in degrees to the right of [ahead]. *)
let side_of t (leg : Legs.leg) ~ahead (side : Legs.side) =
  let what = Legs.led_from leg side in
  let read (s : Way_shown.t) =
    match (what, side) with
    | Some Legs.Wall, Left -> s.walls.on_left
    | Some Wall, Right -> s.walls.on_right
    | Some River, _ -> s.riverbed
    | (Some (Drop | Fence) | None), _ -> None
  in
  let kept_ms = if what = Some Legs.River then river_ms else remembered_ms in
  let found = List.filter_map read (within t kept_ms) in
  if List.length found < least_readings then None
  else
    Option.bind what (fun what ->
        Landmark_lead.middle found
        |> Option.map (fun heading -> (what, wrap (heading -. ahead))))

type way =
  | River of float  (** the way has opened: nothing on its bank pulls aside *)
  | Between of float  (** the sides' own heading *)

(* Alone, a wall only turns the player away from it. *)
let way_on ~lead left right =
  match (left, right) with
  | Some (Legs.River, river), Some (_, wall)
    when wrap (wall -. river) > opens_deg ->
      River river
  | Some (_, wall), Some (Legs.River, river)
    when wrap (river -. wall) > opens_deg ->
      River river
  | Some (Legs.River, river), None | None, Some (Legs.River, river) ->
      River river
  | Some (Legs.River, _), Some (_, wall) | Some (_, wall), Some (Legs.River, _)
    ->
      Between wall
  | Some (_, left), Some (_, right) -> Between (Way_shown.halfway left right)
  | Some (Legs.Wall, left), None -> Between (Float.max left 0.)
  | None, Some (Legs.Wall, right) -> Between (Float.min right 0.)
  | Some _, None | None, Some _ -> Between 0.
  | None, None -> Between lead

let opened t =
  let since = Option.value t.open_since_ms ~default:(newest_ms t) in
  let has_opened = t.has_opened || newest_ms t -. since >= opened_ms in
  { t with open_since_ms = Some since; has_opened }

let follow t (leg : Legs.leg) ~lead =
  let ahead = Option.value t.along ~default:lead in
  let side = side_of t leg ~ahead in
  let from_ahead aside = Some (wrap (ahead +. aside)) in
  match way_on ~lead:(wrap (lead -. ahead)) (side Left) (side Right) with
  | River river ->
      { (opened t) with along = from_ahead river; heading = from_ahead river }
  | Between aim ->
      let way =
        Open_ground.toward (within t remembered_ms) ~aim ~ahead
        |> Option.value ~default:aim
      in
      let way = wrap (ahead +. way) in
      let way =
        if t.has_opened then way
        else Wall_beside.heading t.wall leg.beside ~lead:way
      in
      {
        t with
        along = from_ahead aim;
        heading = Some way;
        open_since_ms = None;
      }

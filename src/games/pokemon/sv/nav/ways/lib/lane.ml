module Legs = Sv_rules.Route_legs

let wrap = Sv_rules.Goal_route.wrap

type t = {
  shown : Way_shown.t list;  (** newest first *)
  wall : Wall_beside.t;
  along : float option;  (** the way by the sides alone *)
  anchor : float option;
      (** the leg's initial lead direction, fixed for the whole leg *)
  road : (float * float) option;
      (** remembered road heading and its time, once a side led *)
  heading : float option;
  open_since_ms : float option;  (** while the river leads *)
  has_opened : bool;  (** on this leg, for good *)
}

let start =
  {
    shown = [];
    wall = Wall_beside.start;
    along = None;
    anchor = None;
    road = None;
    heading = None;
    open_since_ms = None;
    has_opened = false;
  }

(* One picture's open ground is often off the way; 3 s of them together are off
   it less. *)
let remembered_ms = 3_000.

(* The river is out of view for longer than the ground, behind rocks and with the
   camera turned. *)
let river_ms = 8_000.

(* The middle one of three is right with one of them wrong. *)
let least_readings = 3

(* On the slope the mountain's and the river's headings lie about 16 degrees
   apart, at the bend about 34. Between [opens_low_deg] and [opens_high_deg]
   the way blends smoothly from the wall toward the river instead of jumping
   at a single threshold. *)
let opens_low_deg = 25.
let opens_high_deg = 35.

(* A remembered road heading turns gradually as the slope bends (~3-5 deg/s);
   capping the rate prevents single-frame noise from whipping the walk off
   course. A lane never turns further than [max_off_lead_deg] from the current
   lead or [max_off_anchor_deg] from the leg's starting direction, blocking
   cliff plunges and 360-degree boulder orbits. *)
let max_turn_deg_per_s = 28.
let max_off_lead_deg = 60.
let max_off_anchor_deg = 90.
let max_toward_fall_deg = 65.
let max_toward_wall_deg = 12.

type wall_yield = {
  clear_deg : float;
  max_intrusion_deg : float;
  blocked_ahead_s : float;
  blocked_ahead_deg : float;
  drop_aside_s : float;
}

let wall_yield =
  {
    clear_deg = 10.;
    max_intrusion_deg = 110.;
    blocked_ahead_s = 2.5;
    blocked_ahead_deg = 30.;
    drop_aside_s = 1.5;
  }

let max_step_s = 2.
let ms_per_s = 1_000.

(* A wall still there is missed for 2.9 s at most, so one not read for longer
   has ended. *)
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
    anchor = None;
    road = None;
    heading = None;
    open_since_ms = None;
    has_opened = false;
  }

let turning t =
  let without (s : Way_shown.t) =
    { s with walls = { on_left = None; on_right = None }; riverbed = None }
  in
  { t with shown = List.map without t.shown }

let leave t =
  {
    t with
    along = None;
    anchor = None;
    road = None;
    heading = None;
    open_since_ms = None;
  }

let heading t = t.heading

(* What the side is, and its heading in degrees to the right of [ahead]. *)
let side_of t (leg : Legs.leg) ~ahead (side : Legs.side) =
  let what = Legs.led_from leg side in
  let kept_ms = if what = Some Legs.River then river_ms else remembered_ms in
  let found =
    within t kept_ms |> List.filter_map (fun s -> Leg_lead.beside leg s side)
  in
  if List.length found < least_readings then None
  else
    Option.bind what (fun what ->
        Landmark_lead.middle found
        |> Option.map (fun heading -> (what, wrap (heading -. ahead))))

type way =
  | River of float  (** the way has opened: nothing on its bank pulls aside *)
  | Between of float  (** the sides' own heading *)

(* [apart]: how far the other side's heading lies off, away from the river. *)
let along_river river other ~apart =
  match other with
  | None -> River river
  | Some (_, heading) ->
      let gap = apart heading in
      if gap >= opens_high_deg then River river
      else if gap <= opens_low_deg then Between heading
      else
        let blend =
          (gap -. opens_low_deg) /. (opens_high_deg -. opens_low_deg)
        in
        Between (wrap (heading +. (blend *. wrap (river -. heading))))

(* Alone, a wall only turns the player away from it. *)
let way_on ~lead left right =
  match (left, right) with
  | Some (Legs.River, river), other ->
      along_river river other ~apart:(fun heading -> wrap (heading -. river))
  | other, Some (Legs.River, river) ->
      along_river river other ~apart:(fun heading -> wrap (river -. heading))
  | Some (_, left), Some (_, right) -> Between (Way_shown.halfway left right)
  | Some (Legs.Wall, left), None -> Between (Float.max left 0.)
  | None, Some (Legs.Wall, right) -> Between (Float.min right 0.)
  | Some _, None | None, Some _ -> Between 0.
  | None, None -> Between lead

let opened t =
  let since = Option.value t.open_since_ms ~default:(newest_ms t) in
  let has_opened = t.has_opened || newest_ms t -. since >= opened_ms in
  { t with open_since_ms = Some since; has_opened }

let slew ~at_ms ~prev_ms ~prev_h target =
  let dt_s =
    Float.max 0. (Float.min max_step_s ((at_ms -. prev_ms) /. ms_per_s))
  in
  let limit = max_turn_deg_per_s *. dt_s in
  let delta = wrap (target -. prev_h) in
  wrap (prev_h +. Float.max (-.limit) (Float.min limit delta))

let clamp_between ~center ~left_limit ~right_limit target =
  let delta = wrap (target -. center) in
  wrap (center +. Float.max (-.left_limit) (Float.min right_limit delta))

let side_sign = function Legs.Left -> -1. | Right -> 1.

let near_allows_wall_yield t fall_side =
  let fall_sign = side_sign fall_side in
  let has_blocked_ahead (w : Sv_ground_shape.Ways_ahead.way) =
    w.found = Blocked
    && w.at <= wall_yield.blocked_ahead_s
    && Float.abs w.turn <= wall_yield.blocked_ahead_deg
  in
  let has_drop_on_fall (w : Sv_ground_shape.Ways_ahead.way) =
    w.found = Drop
    && w.at <= wall_yield.drop_aside_s
    && fall_sign *. w.turn > 0.
  in
  match
    within t remembered_ms |> List.filter_map (fun (s : Way_shown.t) -> s.near)
  with
  | [] -> false
  | near :: _ ->
      List.exists has_blocked_ahead near.ways
      && not (List.exists has_drop_on_fall near.ways)

let wall_yield_limit t ~anchor ~ahead ~opposite_wall fall_side base_limit =
  match opposite_wall with
  | Some (Legs.Wall, wall_rel) ->
      let toward_fall =
        side_sign fall_side *. wrap (ahead +. wall_rel -. anchor)
      in
      if
        toward_fall > base_limit
        && toward_fall <= wall_yield.max_intrusion_deg
        && near_allows_wall_yield t fall_side
      then Float.min max_off_anchor_deg (toward_fall +. wall_yield.clear_deg)
      else base_limit
  | _ -> base_limit

let anchor_bounds t ~anchor ~ahead ~left ~right (beside : Legs.beside) =
  let limit fall_side side opposite_wall =
    if Legs.can_fall side then
      wall_yield_limit t ~anchor ~ahead ~opposite_wall fall_side
        max_toward_fall_deg
    else if side = Some Legs.Wall then max_toward_wall_deg
    else max_off_anchor_deg
  in
  (limit Legs.Left beside.left right, limit Legs.Right beside.right left)

let steer_road t (leg : Legs.leg) ~at_ms ~anchor ~ahead ~left ~right ~lead
    ~has_cue target =
  let left_limit, right_limit =
    anchor_bounds t ~anchor ~ahead ~left ~right leg.beside
  in
  let target =
    target
    |> clamp_between ~center:lead ~left_limit:max_off_lead_deg
         ~right_limit:max_off_lead_deg
    |> clamp_between ~center:anchor ~left_limit ~right_limit
  in
  if not has_cue then (t.road, target)
  else
    let heading =
      match t.road with
      | None -> target
      | Some (prev_ms, prev_h) -> slew ~at_ms ~prev_ms ~prev_h target
    in
    (Some (at_ms, heading), heading)

let follow_between t (leg : Legs.leg) ~anchor ~lead ~ahead ~left ~right ~now_ms
    aim =
  let open_way = Open_ground.toward (within t remembered_ms) ~aim ~ahead in
  let way = Option.value open_way ~default:aim in
  let way = wrap (ahead +. way) in
  let way =
    if t.has_opened then way
    else Wall_beside.heading t.wall leg.beside ~lead:way
  in
  let leg_has_sides =
    Option.is_some (Legs.led_from leg Left)
    || Option.is_some (Legs.led_from leg Right)
  in
  let has_cue =
    if leg_has_sides then Option.is_some left || Option.is_some right
    else Option.is_some open_way
  in
  let road, heading =
    steer_road t leg ~at_ms:now_ms ~anchor ~ahead ~left ~right ~lead ~has_cue
      way
  in
  {
    t with
    along = Some (wrap (ahead +. aim));
    anchor = Some anchor;
    road;
    heading = Some heading;
    open_since_ms = None;
  }

let follow t (leg : Legs.leg) ~lead =
  let anchor = Option.value t.anchor ~default:lead in
  let ahead = Option.value t.along ~default:lead in
  let side = side_of t leg ~ahead in
  let left = side Left and right = side Right in
  let now_ms = newest_ms t in
  match way_on ~lead:(wrap (lead -. ahead)) left right with
  | River river ->
      let target = wrap (ahead +. river) in
      let road, heading =
        steer_road t leg ~at_ms:now_ms ~anchor ~ahead ~left ~right ~lead
          ~has_cue:true target
      in
      {
        (opened t) with
        along = Some (wrap (ahead +. river));
        anchor = Some anchor;
        road;
        heading = Some heading;
      }
  | Between aim ->
      follow_between t leg ~anchor ~lead ~ahead ~left ~right ~now_ms aim

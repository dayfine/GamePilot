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
  seen_wall : bool;  (** a wall side has been read on this leg *)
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
    seen_wall = false;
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

(* Rate limit and corridor bounds: prevent noise from whipping off course and
   block cliff plunges or wall dives while keeping chasm river readings from
   opening the lane prematurely. *)
type limits = {
  turn_deg_per_s : float;
  off_lead_deg : float;
  off_anchor_deg : float;
  toward_fall_deg : float;
  toward_wall_deg : float;
  initial_chasm_deg : float;
  chasm_river_deg : float;
  wall_straight_deg : float;
}

let limits =
  {
    turn_deg_per_s = 28.;
    off_lead_deg = 60.;
    off_anchor_deg = 90.;
    toward_fall_deg = 55.;
    toward_wall_deg = 12.;
    initial_chasm_deg = 21.;
    chasm_river_deg = 33.;
    wall_straight_deg = 10.;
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

let begin_leg t = { start with shown = t.shown; wall = t.wall }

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

(* What the side is, and its heading in degrees to the right of [ahead].
   Prefer recent readings within [remembered_ms] so a river bend is not held
   back by an 8 s median; fall back to [river_ms] only while occluded. *)
let side_of t (leg : Legs.leg) ~ahead (side : Legs.side) =
  let what = Legs.led_from leg side in
  let read ms =
    within t ms |> List.filter_map (fun s -> Leg_lead.beside leg s side)
  in
  let recent = read remembered_ms in
  let found =
    if List.length recent >= least_readings || what <> Some Legs.River then
      recent
    else read river_ms
  in
  if List.length found < least_readings then None
  else
    Option.bind what (fun what ->
        Landmark_lead.middle found
        |> Option.map (fun heading -> (what, wrap (heading -. ahead))))

type way =
  | River of float  (** the way has opened: nothing on its bank pulls aside *)
  | Parting of float
      (** the sides are parting toward the river: stay on open ground without
          letting [Wall_beside] pull back to the receding wall *)
  | Between of float  (** the sides' own heading *)

(* High on the slope, the wall still runs straight along [ahead] while the
   distant river lies far off to the fall side across the chasm. *)
let is_chasm_river ~river_off ~wall_off =
  river_off > limits.chasm_river_deg && wall_off <= limits.wall_straight_deg

(* [apart]: how far the other side's heading lies off, away from the river. *)
let along_river ~started river other ~apart ~toward_river =
  let river_off = toward_river river in
  match other with
  | None ->
      if (not started) && river_off > limits.initial_chasm_deg then Between 0.
      else River river
  | Some (_, heading) ->
      let gap = apart heading in
      if is_chasm_river ~river_off ~wall_off:(Float.abs heading) then
        Between heading
      else if gap >= opens_high_deg then River river
      else if gap <= opens_low_deg then Between heading
      else
        let blend =
          (gap -. opens_low_deg) /. (opens_high_deg -. opens_low_deg)
        in
        Parting (wrap (heading +. (blend *. wrap (river -. heading))))

(* Alone, a wall only turns the player away from it. *)
let way_on ~started ~lead left right =
  match (left, right) with
  | Some (Legs.River, river), other ->
      along_river ~started river other
        ~apart:(fun heading -> wrap (heading -. river))
        ~toward_river:(fun h -> -.h)
  | other, Some (Legs.River, river) ->
      along_river ~started river other
        ~apart:(fun heading -> wrap (river -. heading))
        ~toward_river:Fun.id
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
  let limit = limits.turn_deg_per_s *. dt_s in
  let delta = wrap (target -. prev_h) in
  wrap (prev_h +. Float.max (-.limit) (Float.min limit delta))

let clamp_between ~center ~left_limit ~right_limit target =
  let delta = wrap (target -. center) in
  wrap (center +. Float.max (-.left_limit) (Float.min right_limit delta))

let anchor_bounds (beside : Legs.beside) =
  let limit side =
    if Legs.can_fall side then limits.toward_fall_deg
    else if side = Some Legs.Wall then limits.toward_wall_deg
    else limits.off_anchor_deg
  in
  (limit beside.left, limit beside.right)

let steer_road t (leg : Legs.leg) ~at_ms ~anchor ~lead ~has_cue target =
  let left_limit, right_limit = anchor_bounds leg.beside in
  let target =
    target
    |> clamp_between ~center:lead ~left_limit:limits.off_lead_deg
         ~right_limit:limits.off_lead_deg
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

let follow_between t (leg : Legs.leg) ~parting ~anchor ~lead ~ahead ~left ~right
    ~now_ms aim =
  let open_way = Open_ground.toward (within t remembered_ms) ~aim ~ahead in
  let way = Option.value open_way ~default:aim in
  let way = wrap (ahead +. way) in
  let way =
    if t.has_opened || parting then way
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
    steer_road t leg ~at_ms:now_ms ~anchor ~lead ~has_cue way
  in
  let along = if has_cue then Some (wrap (ahead +. aim)) else t.along in
  {
    t with
    along;
    anchor = Some anchor;
    road;
    heading = Some heading;
    open_since_ms = None;
  }

let side_deg = 90.

let anchor_of ~came (leg : Legs.leg) =
  match (leg.go, leg.toward) with
  | Ahead, None -> Some came
  | To_the side, None -> Some (wrap (came +. Leg_turn.to_the side side_deg))
  | _, Some _ -> None

let has_wall left right =
  match (left, right) with
  | Some (Legs.Wall, _), _ | _, Some (Legs.Wall, _) -> true
  | _ -> false

let follow ?anchor t (leg : Legs.leg) ~lead =
  let init_anchor = Option.value anchor ~default:lead in
  let anchor = Option.value t.anchor ~default:init_anchor in
  let ahead = Option.value t.along ~default:anchor in
  let side = side_of t leg ~ahead in
  let left = side Left and right = side Right in
  let now_ms = newest_ms t in
  let t = { t with seen_wall = t.seen_wall || has_wall left right } in
  let started = t.seen_wall || Option.is_some t.open_since_ms in
  match way_on ~started ~lead:(wrap (lead -. ahead)) left right with
  | River river ->
      let target = wrap (ahead +. river) in
      let road, heading =
        steer_road t leg ~at_ms:now_ms ~anchor ~lead ~has_cue:true target
      in
      {
        (opened t) with
        along = Some (wrap (ahead +. river));
        anchor = Some anchor;
        road;
        heading = Some heading;
      }
  | Parting aim ->
      follow_between t leg ~parting:true ~anchor ~lead ~ahead ~left ~right
        ~now_ms aim
  | Between aim ->
      follow_between t leg ~parting:false ~anchor ~lead ~ahead ~left ~right
        ~now_ms aim

type position = { east_ms : float; north_ms : float; walled : bool }

let origin = { east_ms = 0.; north_ms = 0.; walled = false }
let north = 0.
let east = 90.
let south = 180.
let west = 270.
let half_turn_deg = 180.

let moved p ~heading_deg ~moved_ms =
  match heading_deg with
  | h when h = north -> { p with north_ms = p.north_ms +. moved_ms }
  | h when h = south -> { p with north_ms = p.north_ms -. moved_ms }
  | h when h = east -> { p with east_ms = p.east_ms +. moved_ms }
  | h when h = west -> { p with east_ms = p.east_ms -. moved_ms }
  | h ->
      let r = h *. Float.pi /. half_turn_deg in
      {
        p with
        east_ms = p.east_ms +. (moved_ms *. Float.sin r);
        north_ms = p.north_ms +. (moved_ms *. Float.cos r);
      }

type kind = South_wall | West_wall | East_wall | Start_row | Column | Far_wall
type goal = { kind : kind; lane : int option }

type t = {
  number : int;
  side : Swsh_rules.side option;
  lane_ms : int;
  band_ms : float;
  goals : goal list;
  position : position;
  stalls : int;
  goal_steps : int;
}

let half = 2
let offset number = number mod half = 0

let lane_goals ~south_wall n =
  let back = if south_wall then South_wall else Start_row in
  List.map (fun kind -> { kind; lane = Some n }) [ Column; Far_wall; back ]

let side_wall = function Some Swsh_rules.East -> East_wall | _ -> West_wall

(* East of the corner's wall for the west side, west of it for the east. *)
let away_from_wall = function Some Swsh_rules.East -> -1. | _ -> 1.

let start ~number ~side ~south_wall ~lanes ~lane_ms position =
  let corner =
    List.map
      (fun kind -> { kind; lane = None })
      [ (if south_wall then South_wall else Start_row); side_wall side ]
  in
  let goals = corner @ List.concat (List.init lanes (lane_goals ~south_wall)) in
  let band_ms = float_of_int (lanes * lane_ms) in
  {
    number;
    side;
    lane_ms;
    band_ms;
    goals;
    position;
    stalls = 0;
    goal_steps = 0;
  }

(* Within this of a row or column counts as there. *)
let reach_ms = 100.

let column_ms t n =
  away_from_wall t.side
  *. float_of_int
       ((n * t.lane_ms) + if offset t.number then t.lane_ms / half else 0)

let from_wall_ms t = away_from_wall t.side *. t.position.east_ms
let to_column t n = column_ms t n -. t.position.east_ms

(* The start row is where the last pen's mat shows below the player, or, with
   no mat in view, back as far south as the herd has gone north. *)
let reached t ~mat_behind goal =
  match (goal.kind, goal.lane) with
  | Start_row, _ -> mat_behind || t.position.north_ms <= reach_ms
  | Column, Some n -> Float.abs (to_column t n) <= reach_ms
  | _ -> false

let rec settle t ~mat_behind =
  match t.goals with
  | goal :: rest when reached t ~mat_behind goal ->
      let position =
        if goal.kind = Start_row then { t.position with north_ms = 0. }
        else t.position
      in
      settle
        { t with goals = rest; position; stalls = 0; goal_steps = 0 }
        ~mat_behind
  | _ -> t

type step = { heading_deg : float; hold_ms : int }

let toward heading_deg ms ~step_ms =
  Some { heading_deg; hold_ms = min step_ms (int_of_float (Float.abs ms)) }

let goal_step t ~step_ms goal =
  let full = float_of_int step_ms in
  match (goal.kind, goal.lane) with
  | Start_row, _ -> toward south t.position.north_ms ~step_ms
  | South_wall, _ -> toward south full ~step_ms
  | West_wall, _ -> toward west full ~step_ms
  | East_wall, _ -> toward east full ~step_ms
  | Far_wall, _ -> toward north full ~step_ms
  | Column, Some n ->
      let d = to_column t n in
      toward (if d > 0. then east else west) d ~step_ms
  | Column, None -> None

let next_step t ~step_ms =
  match t.goals with [] -> None | goal :: _ -> goal_step t ~step_ms goal

(* A step that moved less than this did not move. *)
let still_ms = 100.
let stalls_to_end = 2

(* A lane's goal gives up sooner than the corner's: the next lane covers what
   it missed. *)
let lane_goal_steps = 20
let corner_goal_steps = 60

let max_goal_steps goal =
  match goal.lane with Some _ -> lane_goal_steps | None -> corner_goal_steps

let anchored position = function
  | West_wall | East_wall -> { position with east_ms = 0.; walled = true }
  | South_wall -> { position with north_ms = 0. }
  | _ -> position

let after_step t step ~moved_ms ~stalled =
  let position = moved t.position ~heading_deg:step.heading_deg ~moved_ms in
  let still = stalled || moved_ms < still_ms in
  let stalls = if still then t.stalls + 1 else 0 in
  let goal_steps = t.goal_steps + 1 in
  match t.goals with
  | goal :: rest
    when stalls >= stalls_to_end || goal_steps >= max_goal_steps goal ->
      ( {
          t with
          goals = rest;
          position = anchored position goal.kind;
          stalls = 0;
          goal_steps = 0;
        },
        Some goal )
  | _ -> ({ t with position; stalls; goal_steps }, None)

let chased t ~heading_deg ~moved_ms =
  { t with position = moved t.position ~heading_deg ~moved_ms }

let kind_name = function
  | South_wall -> "south wall"
  | West_wall -> "west wall"
  | East_wall -> "east wall"
  | Start_row -> "start row"
  | Column -> "column"
  | Far_wall -> "far wall"

let goal_name goal =
  match goal.lane with
  | Some n -> Printf.sprintf "lane %d %s" (n + 1) (kind_name goal.kind)
  | None -> kind_name goal.kind

let ms_per_s = 1000.

let step_text s ended =
  Printf.sprintf "walk %.0f deg %d ms%s" s.heading_deg s.hold_ms
    (Option.fold ~none:""
       ~some:(fun g -> ", " ^ goal_name g ^ " reached")
       ended)

let side_text t =
  Option.fold ~none:""
    ~some:(fun s -> Printf.sprintf " (%s side)" (Swsh_rules.side_name s))
    t.side

let describe t =
  let goal = match t.goals with g :: _ -> goal_name g | [] -> "sweep done" in
  Printf.sprintf "sweep %d%s, %s, %.1f s E %.1f s N" t.number (side_text t) goal
    (t.position.east_ms /. ms_per_s)
    (t.position.north_ms /. ms_per_s)

type lane_mark = { lane : int; started_ms : float; wool : int }

let sweep_name t =
  let inward = if t.side = Some Swsh_rules.East then "west" else "east" in
  Printf.sprintf "sweep %d%s%s" t.number (side_text t)
    (if offset t.number then " (half a lane " ^ inward ^ ")" else "")

let lane_line t ~lane ~ms ~wool:(first, last) =
  Printf.sprintf "SwSh herd %s, lane %d: %.1f s, wool in the pen %d -> %d."
    (sweep_name t) (lane + 1) (ms /. ms_per_s) first last

let current_lane t = match t.goals with g :: _ -> g.lane | [] -> None

let lane_change t mark ~now ~wool =
  let ended =
    Option.map
      (fun m ->
        lane_line t ~lane:m.lane ~ms:(now -. m.started_ms) ~wool:(m.wool, wool))
      mark
  in
  match (mark, current_lane t) with
  | Some m, Some n when m.lane = n -> (mark, None)
  | _, None -> (None, ended)
  | _, Some lane -> (Some { lane; started_ms = now; wool }, ended)

let sweep_line t ~ms ~wool:(first, last) =
  Printf.sprintf "SwSh herd %s: %.1f s, wool in the pen %d -> %d."
    (sweep_name t) (ms /. ms_per_s) first last

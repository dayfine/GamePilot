type position = { east_ms : float; north_ms : float }

let origin = { east_ms = 0.; north_ms = 0. }
let north = 0.
let east = 90.
let south = 180.
let west = 270.

let moved p ~heading_deg ~moved_ms =
  match heading_deg with
  | h when h = north -> { p with north_ms = p.north_ms +. moved_ms }
  | h when h = south -> { p with north_ms = p.north_ms -. moved_ms }
  | h when h = east -> { p with east_ms = p.east_ms +. moved_ms }
  | h when h = west -> { p with east_ms = p.east_ms -. moved_ms }
  | _ -> p

type kind = South_wall | West_wall | Start_row | Column | Far_wall
type goal = { kind : kind; lane : int option }

type t = {
  number : int;
  lane_ms : int;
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

let start ~number ~south_wall ~lanes ~lane_ms position =
  let corner =
    List.map
      (fun kind -> { kind; lane = None })
      [ (if south_wall then South_wall else Start_row); West_wall ]
  in
  let goals = corner @ List.concat (List.init lanes (lane_goals ~south_wall)) in
  { number; lane_ms; goals; position; stalls = 0; goal_steps = 0 }

(* Within this of a row or column counts as there. *)
let reach_ms = 100.

let column_ms t n =
  float_of_int
    ((n * t.lane_ms) + if offset t.number then t.lane_ms / half else 0)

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
  | West_wall -> { position with east_ms = 0. }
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

let describe t =
  let goal = match t.goals with g :: _ -> goal_name g | [] -> "sweep done" in
  Printf.sprintf "sweep %d, %s, %.1f s E %.1f s N" t.number goal
    (t.position.east_ms /. ms_per_s)
    (t.position.north_ms /. ms_per_s)

type lane_mark = { lane : int; started_ms : float; wool : int }

let sweep_name number =
  Printf.sprintf "sweep %d%s" number
    (if offset number then " (half a lane east)" else "")

let lane_line ~number ~lane ~ms ~wool:(first, last) =
  Printf.sprintf "SwSh herd %s, lane %d: %.1f s, wool in the pen %d -> %d."
    (sweep_name number) (lane + 1) (ms /. ms_per_s) first last

let current_lane t = match t.goals with g :: _ -> g.lane | [] -> None

let lane_change t mark ~now ~wool =
  let ended =
    Option.map
      (fun m ->
        lane_line ~number:t.number ~lane:m.lane ~ms:(now -. m.started_ms)
          ~wool:(m.wool, wool))
      mark
  in
  match (mark, current_lane t) with
  | Some m, Some n when m.lane = n -> (mark, None)
  | _, None -> (None, ended)
  | _, Some lane -> (Some { lane; started_ms = now; wool }, ended)

let sweep_line ~number ~ms ~wool:(first, last) =
  Printf.sprintf "SwSh herd %s: %.1f s, wool in the pen %d -> %d."
    (sweep_name number) (ms /. ms_per_s) first last

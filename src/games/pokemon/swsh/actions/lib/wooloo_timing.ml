module Sweep = Wooloo_sweep

type goal_mark = { number : int; left : int; name : string; started_ms : float }
type t = { lane : Sweep.lane_mark option; goal : goal_mark option }

let start = { lane = None; goal = None }
let ms_per_s = 1000.

let goal_line ~now (g : goal_mark) =
  Printf.sprintf "SwSh herd sweep %d, %s: %.1f s." g.number g.name
    ((now -. g.started_ms) /. ms_per_s)

let goal_change (w : Sweep.t) mark ~now =
  let left = List.length w.goals in
  let ended = Option.map (goal_line ~now) mark in
  match (mark, w.goals) with
  | Some g, _ when g.number = w.number && g.left = left -> (mark, None)
  | _, [] -> (None, ended)
  | _, goal :: _ ->
      let name = Sweep.goal_name goal in
      (Some { number = w.number; left; name; started_ms = now }, ended)

let follow t (w : Sweep.t) ~now ~wool =
  let goal, goal_ended = goal_change w t.goal ~now in
  let lane, lane_ended = Sweep.lane_change w t.lane ~now ~wool in
  ({ lane; goal }, List.filter_map Fun.id [ goal_ended; lane_ended ])

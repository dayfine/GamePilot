module L = Minigame_loop

type direction = Left | Right | Up | Down
type press = Toggle_tool | Move_cursor of direction | Strike

type look = {
  dialog_shown : bool;
  on_mining_screen : bool;
  gauge_integrity : int option;
  selected_tool : Mining_wall.tool option;
  read_wall :
    cursor:int * int ->
    prev:Mining_wall.visible_cell array array option ->
    announced_items:int ->
    integrity:int ->
    Mining_wall.observation;
}

type observation = {
  wall : Mining_wall.observation;
  selected_tool : Mining_wall.tool option;
  integrity : int;
  gauge_collapsed : bool;
}

type memory = {
  goal : Mining_goal.goal;
  tally : Mining_goal.tally;
  announced_items : int;
  cursor : int * int;
  tool : Mining_wall.tool;
  integrity : int;
  prev_grid : Mining_wall.visible_cell array array option;
  hits : int array array;
  bailed : bool;
}

type action = Mining_solver.action

let start_cursor = (6, 4)
let max_moves = 65
let pickaxe_settle_ms = 420
let hammer_settle_ms = 800
let max_hits_per_cell = 3
let log_period = 8
let min_moves_before_exit = 3

let pickaxe_decay_kernel =
  [ (0, 0, 2); (-1, 0, 1); (1, 0, 1); (0, -1, 1); (0, 1, 1) ]

let hammer_decay_kernel =
  List.concat_map
    (fun dr ->
      List.map
        (fun dc -> (dc, dr, if dc = 0 || dr = 0 then 2 else 1))
        [ -1; 0; 1 ])
    [ -1; 0; 1 ]

let start ~goal ~tally ~announced_items =
  {
    goal;
    tally;
    announced_items;
    cursor = start_cursor;
    tool = Mining_wall.Pickaxe;
    integrity = Mining_wall.max_integrity;
    prev_grid = None;
    hits = Array.init Mining_wall.rows (fun _ -> Array.make Mining_wall.cols 0);
    bailed = false;
  }

let bailed m = m.bailed
let is_covered = function Mining_wall.Covered _ -> true | _ -> false

let mask_row hits_row row =
  Array.iteri
    (fun c cell ->
      if hits_row.(c) >= max_hits_per_cell && is_covered cell then
        row.(c) <- Mining_wall.Clear_empty)
    row

let mask_exhausted_cells hits (obs : Mining_wall.observation) =
  Array.iteri (fun r row -> mask_row hits.(r) row) obs.grid

let read m look =
  let gauge_collapsed =
    match look.gauge_integrity with Some 0 -> m.integrity > 0 | _ -> false
  in
  let integrity = if gauge_collapsed then 0 else m.integrity in
  let wall =
    look.read_wall ~cursor:m.cursor ~prev:m.prev_grid
      ~announced_items:m.announced_items ~integrity
  in
  mask_exhausted_cells m.hits wall;
  { wall; selected_tool = look.selected_tool; integrity; gauge_collapsed }

let observe m ~step look =
  if look.dialog_shown then L.Ended "Wall finished / collapsed dialog detected."
  else if step >= min_moves_before_exit && not look.on_mining_screen then
    L.Ended "Mining wall screen ended; handing off to dig yield reader."
  else L.Playing (read m look)

let progress _ (obs : observation) =
  {
    L.done_ = List.length obs.wall.uncovered_ids;
    total = obs.wall.announced_items;
    budget_left = Some obs.integrity;
  }

let decide m ~stalled:_ (obs : observation) =
  if m.bailed then L.Move (L.Act, Mining_solver.Bail_collapse)
  else L.Move (L.Act, Mining_solver.decide ~goal:m.goal ~tally:m.tally obs.wall)

let cell_char = function
  | Mining_wall.Covered d -> Char.chr (Char.code '0' + min 9 d)
  | Mining_wall.Clear_empty -> '.'
  | Mining_wall.Clear_iron -> '#'
  | Mining_wall.Clear_item { kind = Mining_goal.Shard_l; _ } -> 'L'
  | Mining_wall.Clear_item { kind = Mining_goal.Shard_s; _ } -> 'S'
  | Mining_wall.Clear_item { kind = Mining_goal.Other; _ } -> 'o'

let grid_lines (obs : Mining_wall.observation) =
  List.init obs.rows (fun r ->
      let line = String.init obs.cols (fun c -> cell_char obs.grid.(r).(c)) in
      Printf.sprintf "grid[%d]: %s" r line)

let tool_name = function Mining_wall.Hammer -> "Hammer" | Pickaxe -> "Pickaxe"

let move_line m ~step = function
  | Mining_solver.Bail_collapse ->
      if m.bailed then []
      else [ "No wanted shards found; bailing with Hammer!" ]
  | Mining_solver.Strike { tool; col; row } ->
      [
        Printf.sprintf "Move %d: %s (%d,%d)" (step + 1) (tool_name tool) col row;
      ]

let notes m ~step (obs : observation) action =
  let sync =
    if obs.gauge_collapsed then
      [ Printf.sprintf "Crack gauge sync: local=%d -> collapsed" m.integrity ]
    else []
  in
  let grid =
    if step = 0 || step mod log_period = 0 then grid_lines obs.wall else []
  in
  sync @ grid @ move_line m ~step action

let tool_inputs m (obs : observation) wanted =
  let current = Option.value obs.selected_tool ~default:m.tool in
  if current <> wanted then [ L.Press Toggle_tool ] else []

let repeat dir n = List.init (abs n) (fun _ -> L.Press (Move_cursor dir))

let cursor_inputs ~dx ~dy =
  let cols =
    if dx > 0 then repeat Right dx else if dx < 0 then repeat Left dx else []
  in
  let rows =
    if dy > 0 then repeat Down dy else if dy < 0 then repeat Up dy else []
  in
  cols @ rows

let settle_ms = function
  | Mining_wall.Hammer -> hammer_settle_ms
  | Mining_wall.Pickaxe -> pickaxe_settle_ms

let inputs m obs = function
  | Mining_solver.Bail_collapse ->
      tool_inputs m obs Mining_wall.Hammer
      @ [ L.Press Strike; L.Wait_ms hammer_settle_ms ]
  | Mining_solver.Strike { tool; col; row } ->
      let cur_c, cur_r = m.cursor in
      tool_inputs m obs tool
      @ cursor_inputs ~dx:(col - cur_c) ~dy:(row - cur_r)
      @ [ L.Press Strike; L.Wait_ms (settle_ms tool) ]

let decay_cell grid dmg c r =
  if Mining_wall.in_bounds ~col:c ~row:r then
    match grid.(r).(c) with
    | Mining_wall.Covered d ->
        grid.(r).(c) <-
          (if d <= dmg then Mining_wall.Clear_empty
           else Mining_wall.Covered (d - dmg))
    | _ -> ()

(* The grid as the strike should leave it: the reader keeps these values for
   the cells the cursor hides on the next look. *)
let decayed_grid grid ~tool ~col ~row =
  let grid = Array.map Array.copy grid in
  let kernel =
    match tool with
    | Mining_wall.Pickaxe -> pickaxe_decay_kernel
    | Mining_wall.Hammer -> hammer_decay_kernel
  in
  List.iter
    (fun (dc, dr, dmg) -> decay_cell grid dmg (col + dc) (row + dr))
    kernel;
  grid

let hit hits ~col ~row =
  let hits = Array.map Array.copy hits in
  hits.(row).(col) <- hits.(row).(col) + 1;
  hits

let integrity_after (obs : observation) tool =
  max 0 (obs.integrity - Mining_wall.tool_cost tool)

let remember_bail m (obs : observation) =
  {
    m with
    tool = Mining_wall.Hammer;
    integrity = integrity_after obs Mining_wall.Hammer;
    prev_grid = Some obs.wall.grid;
    bailed = true;
  }

let remember_strike m (obs : observation) ~tool ~col ~row =
  let grid = decayed_grid obs.wall.grid ~tool ~col ~row in
  {
    m with
    cursor = (col, row);
    tool;
    integrity = integrity_after obs tool;
    prev_grid = Some grid;
    hits = hit m.hits ~col ~row;
  }

let remember m obs = function
  | Mining_solver.Bail_collapse -> remember_bail m obs
  | Mining_solver.Strike { tool; col; row } ->
      remember_strike m obs ~tool ~col ~row

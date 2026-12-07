module MM = Mining_minigame

type t = {
  mutable wall : Mining_wall.wall;
  mutable cursor : int * int;
  mutable tool : Mining_wall.tool;
  mutable strikes : (Mining_wall.tool * int * int) list;
  mutable waits : int list;
  mutable clock_ms : float;
}

let create wall =
  {
    wall;
    cursor = MM.start_cursor;
    tool = Mining_wall.Pickaxe;
    strikes = [];
    waits = [];
    clock_ms = 0.;
  }

let wall t = t.wall
let strikes t = List.rev t.strikes
let waits_ms t = List.rev t.waits
let clamp lo hi v = max lo (min hi v)

let move t (dc, dr) =
  let c, r = t.cursor in
  t.cursor <-
    ( clamp 0 (Mining_wall.cols - 1) (c + dc),
      clamp 0 (Mining_wall.rows - 1) (r + dr) )

let other_tool = function
  | Mining_wall.Hammer -> Mining_wall.Pickaxe
  | Mining_wall.Pickaxe -> Mining_wall.Hammer

let act t = function
  | MM.Toggle_tool -> t.tool <- other_tool t.tool
  | MM.Move_cursor Left -> move t (-1, 0)
  | MM.Move_cursor Right -> move t (1, 0)
  | MM.Move_cursor Up -> move t (0, -1)
  | MM.Move_cursor Down -> move t (0, 1)
  | MM.Strike ->
      let col, row = t.cursor in
      t.strikes <- (t.tool, col, row) :: t.strikes;
      t.wall <- Mining_wall.strike t.wall ~tool:t.tool ~col ~row

let read_wall t ~cursor:_ ~prev:_ ~announced_items ~integrity =
  let seen = Mining_wall.observe t.wall in
  { seen with announced_items; integrity; collapsed = integrity <= 0 }

let look t () =
  Ok
    {
      MM.dialog_shown = Mining_wall.is_finished t.wall;
      on_mining_screen = true;
      gauge_integrity = Some (Mining_wall.integrity t.wall);
      selected_tool = Some t.tool;
      read_wall = read_wall t;
    }

let wait t ms =
  t.waits <- ms :: t.waits;
  t.clock_ms <- t.clock_ms +. float_of_int ms

let game_steps t =
  {
    Mining_loop.look = look t;
    act = act t;
    wait = wait t;
    now = (fun () -> t.clock_ms);
    log = ignore;
  }

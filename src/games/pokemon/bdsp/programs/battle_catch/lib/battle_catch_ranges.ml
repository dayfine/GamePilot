type limits = {
  max_slot : int;
  max_move : int;
  floor_min_pct : int;
  floor_max_pct : int;
  default_floor_pct : int;
  default_max_balls : int;
  max_balls : int;
  min_turns : int;
  default_max_turns : int;
  max_turns : int;
  pocket_bound : int;
  max_row : int;
  default_status_move : int;
  max_status_tries : int;
  default_fs_move : int;
  default_wall_slot : int;
}

let lim =
  {
    max_slot = 6;
    max_move = 4;
    floor_min_pct = 15;
    floor_max_pct = 80;
    default_floor_pct = 30;
    default_max_balls = 60;
    max_balls = 99;
    min_turns = 10;
    default_max_turns = 80;
    max_turns = 200;
    pocket_bound = 5;
    max_row = 20;
    default_status_move = 3;
    max_status_tries = 15;
    default_fs_move = 2;
    default_wall_slot = 6;
  }

let int_opt ~key ~default ~min ~max opts =
  let v = Option.value ~default (Run_options.int opts key) in
  if v < min || v > max then
    Error (Printf.sprintf "%s=%d out of range [%d..%d]" key v min max)
  else Ok v

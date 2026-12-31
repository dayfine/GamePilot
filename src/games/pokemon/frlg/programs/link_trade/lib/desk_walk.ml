open Grid_geometry

type game_steps = {
  walk_legs :
    facing:Direction.t ->
    Frlg_actions.Room_legs.leg list ->
    (unit, string) result;
  dialog_up : unit -> bool;
  clear_scene : unit -> (unit, string) result;
  read_column : unit -> int option;
  tap : Direction.t -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind
let desk_x = Frlg_overworld.Standard_center.direct_corner_front.x
let nurse_front = Frlg_overworld.Standard_center.nurse_front
let max_column_taps = 6

(* Tiles of the walk on the coded rooms (Frlg_overworld.Standard_center):
   the stairs on both floors, the east wall's last tile, and the tap counts
   that stop on the counter, the east wall and the Direct Corner counter. *)
let stairs : Tile_pos.t = { x = 1; y = 6 }
let east_wall_x = 13
let enter_steps = 5
let into_wall_taps = 14
let back_west_taps = east_wall_x - desk_x
let north_taps = 3

let entry_legs =
  Frlg_actions.Room_legs.
    [
      leg ~warp:Fade North 1;
      leg North enter_steps;
      leg South (stairs.y - nurse_front.y);
      leg ~warp:Fade West (nurse_front.x - stairs.x);
    ]

let approach_legs =
  Frlg_actions.Room_legs.
    [ leg East into_wall_taps; leg West back_west_taps; leg North north_taps ]

(* Taps toward desk_x until the column reads it, then one north to face the
   attendant (the counter stops a step). *)
let rec to_desk_column steps taps_left =
  match steps.read_column () with
  | Some x when x = desk_x ->
      steps.tap Direction.North;
      Ok ()
  | Some x when taps_left > 0 ->
      steps.log (Printf.sprintf "[Desk] column %d, tapping toward %d" x desk_x);
      steps.tap (if x < desk_x then Direction.East else Direction.West);
      to_desk_column steps (taps_left - 1)
  | Some x ->
      Error
        (Printf.sprintf "desk column: at x = %d after %d taps" x max_column_taps)
  | None -> Error "desk column: the 2F room's right edge does not read"

let settle steps =
  steps.tap Direction.North;
  to_desk_column steps max_column_taps

let walk steps ~facing =
  let* () = steps.walk_legs ~facing entry_legs in
  let tutorial = steps.dialog_up () in
  let* () =
    if tutorial then (
      steps.log "[Desk] first visit: the tutorial";
      steps.clear_scene ())
    else Ok ()
  in
  let after_stairs = if tutorial then Direction.North else West in
  let* () = steps.walk_legs ~facing:after_stairs approach_legs in
  to_desk_column steps max_column_taps

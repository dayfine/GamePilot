(* GamePilot's own step route for the Day Care egg on Four Island. *)

open Grid_geometry

type leg = { direction : Direction.t; tiles : int; to_wall : bool }

type move =
  | Walk of leg
  | Tap_ahead of leg
  | Leave_house
  | Reenter_house
  | Mount_bike
  | Ride of leg

let wall direction tiles = { direction; tiles; to_wall = true }

let house_exit =
  [
    Walk (wall South 3);
    Walk { direction = East; tiles = 2; to_wall = false };
    Leave_house;
  ]

(* The user's lap from (18, 14), each leg to a wall; none rides north or
   south, the only ways into a sign that show its box. *)
let row_16_east = 10
let row_22_west = 21
let lap_back = 22
let roll_leg = wall East 2

let lap =
  [
    wall South 2;
    wall East row_16_east;
    wall South 7;
    roll_leg;
    wall North 1;
    wall West row_22_west;
    wall North 8;
    wall East 9;
  ]

let door_leg = wall East 6

(* Out and back on row 22: pads a count the laps' leg ends miss. *)
let filler = [ wall East lap_back; wall West lap_back ]
let filler_steps = 2 * lap_back
let prep_steps = 254

(* The user's route inside the house, from the drop-off spot (2, 4); each wall
   leg ends on the house's west wall (x 1), east wall (x 11) or the counter
   (y 4). *)
let house_crossing = 10
let house_loops = 12

let house_route =
  [ Walk (wall South 3); Walk (wall West 1) ]
  @ List.concat
      (List.init house_loops (fun _ ->
           [ Walk (wall East house_crossing); Walk (wall West house_crossing) ]))
  @ [
      Walk (wall North 3);
      Walk (wall South 3);
      Walk { direction = East; tiles = 3; to_wall = false };
      Leave_house;
      Reenter_house;
      Tap_ahead { direction = North; tiles = 1; to_wall = false };
    ]

(* Where the prep's legs end in [lap]: after south 7, at (28, 23). *)
let prep_end_in_lap = 3

let move_steps = function
  | Walk leg | Tap_ahead leg | Ride leg -> leg.tiles
  | Leave_house | Reenter_house | Mount_bike -> 0

let steps moves = List.fold_left (fun n m -> n + move_steps m) 0 moves
let house_steps = steps house_exit

let rec drop n = function
  | _ :: rest when n > 0 -> drop (n - 1) rest
  | legs -> legs

(* [lap] round and round from its leg [skip] until [left] is used up at a
   leg's end, or [None]. Every leg takes a step, so this ends. *)
let lap_legs ~skip left =
  let rec go acc left = function
    | _ when left = 0 -> Some (List.rev acc)
    | [] -> go acc left lap
    | leg :: _ when leg.tiles > left -> None
    | leg :: rest -> go (leg :: acc) (left - leg.tiles) rest
  in
  go [] left (drop skip lap)

let is_back_west leg = leg.direction = West && leg.tiles = row_22_west

(* [k] fillers after the last west 21, where the player is at (9, 22). *)
let with_fillers k legs =
  let rev = List.rev legs in
  let rec split before = function
    | [] -> None
    | leg :: rest when is_back_west leg ->
        let pads = List.concat (List.init k (fun _ -> filler)) in
        Some (List.rev_append rest (leg :: pads) @ before)
    | leg :: rest -> split (leg :: before) rest
  in
  if k = 0 then Some legs else split [] rev

(* The fewest fillers with which the laps end on [n] steps. *)
let legs_along ~skip n =
  let rec try_k k =
    if filler_steps * k > n then
      Error (Printf.sprintf "no leg of the loop ends %d steps on" n)
    else
      match
        Option.bind (lap_legs ~skip (n - (filler_steps * k))) (with_fillers k)
      with
      | Some legs -> Ok legs
      | None -> try_k (k + 1)
  in
  if n < 0 then Error (Printf.sprintf "%d steps" n) else try_k 0

let ride_legs n =
  if n = 0 then Ok []
  else
    Result.map
      (fun legs -> door_leg :: legs)
      (legs_along ~skip:0 (n - door_leg.tiles))

let route ~steps =
  ride_legs (steps - house_steps)
  |> Result.map (fun legs ->
         house_exit @ (Mount_bike :: List.map (fun l -> Ride l) legs))

let route_on ~steps =
  if steps <= prep_steps then
    Error (Printf.sprintf "%d steps is not past %d" steps prep_steps)
  else
    Result.map
      (List.map (fun l -> Ride l))
      (legs_along ~skip:prep_end_in_lap (steps - prep_steps))

let ends_at start legs =
  List.fold_left
    (fun (x, y) leg ->
      match leg.direction with
      | North -> (x, y - leg.tiles)
      | South -> (x, y + leg.tiles)
      | East -> (x + leg.tiles, y)
      | West -> (x - leg.tiles, y))
    start legs

type ride_report = { steps_before : int; leg : leg; tiles_in : int }

type game_steps = {
  walk : leg -> int option;
  tap_ahead : leg -> unit;
  leave_house : unit -> bool;
  reenter_house : unit -> bool;
  mount_bike : unit -> bool;
  ride : leg -> int option;
  log : string -> unit;
}

let describe leg =
  Printf.sprintf "%s %d%s"
    (Direction.name leg.direction)
    leg.tiles
    (if leg.to_wall then " (to wall)" else "")

let report_box g ~steps_before leg tiles_in =
  g.log
    (Printf.sprintf
       "Step route: a box showed on %s, about %d tiles in, %d steps counted \
        before the leg."
       (describe leg) tiles_in steps_before);
  Some { steps_before; leg; tiles_in }

let no_door_fade =
  "no door fade after the walk onto the mat: the house's taps were off, so the \
   count is wrong"

let no_reentry_fade =
  "no door fade on the way back in: the player is not below the door, so the \
   count is unsure"

let no_bike =
  "SELECT showed a box, not the bike: register the Bicycle on SELECT"

let do_move g ~steps_before = function
  | Walk leg -> Ok (Option.bind (g.walk leg) (report_box g ~steps_before leg))
  | Tap_ahead leg ->
      g.tap_ahead leg;
      Ok None
  | Leave_house -> if g.leave_house () then Ok None else Error no_door_fade
  | Reenter_house ->
      if g.reenter_house () then Ok None else Error no_reentry_fade
  | Mount_bike -> if g.mount_bike () then Ok None else Error no_bike
  | Ride leg -> Ok (Option.bind (g.ride leg) (report_box g ~steps_before leg))

let move_name = function
  | Walk leg -> "walk " ^ describe leg
  | Tap_ahead leg -> "tap ahead " ^ describe leg
  | Ride leg -> "ride " ^ describe leg
  | Leave_house -> "out of the house"
  | Reenter_house -> "back into the house"
  | Mount_bike -> "on the bike"

let rec walk_moves g ~n ~seen = function
  | [] -> Ok (List.rev seen)
  | m :: rest -> (
      g.log (Printf.sprintf "Step route: %s, %d steps before." (move_name m) n);
      match do_move g ~steps_before:n m with
      | Error _ as e -> e
      | Ok box ->
          let seen = Option.fold ~none:seen ~some:(fun b -> b :: seen) box in
          walk_moves g ~n:(n + move_steps m) ~seen rest)

let walk_route g moves =
  g.log (Printf.sprintf "Step route: %d steps." (steps moves));
  walk_moves g ~n:0 ~seen:[] moves

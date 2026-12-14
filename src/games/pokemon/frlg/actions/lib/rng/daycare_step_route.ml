(* GamePilot's own step route for the Day Care egg on Four Island. *)

open Grid_geometry
module M = Menu_input

type leg = { direction : Direction.t; tiles : int; to_wall : bool }
type move = Walk of leg | Leave_house | Mount_bike | Ride of leg

let wall direction tiles = { direction; tiles; to_wall = true }

let house_exit =
  [
    Walk (wall South 3);
    Walk { direction = East; tiles = 2; to_wall = false };
    Leave_house;
  ]

(* The loop's legs after its first, from (18, 14): to the walls at row 17,
   x 29, row 24, row 14, x 8 and row 13; clear of the Pokemon Center's front
   and its sign. *)
let row_16_east = 10
let col_28_north = 8
let row_15_west = 19
let roll_leg = wall North col_28_north

let loop_rest =
  [
    wall South 2;
    wall East row_16_east;
    wall South 7;
    roll_leg;
    wall West row_15_west;
    wall North 1;
  ]

let door_legs = wall East 6 :: loop_rest
let lap = wall East 9 :: loop_rest
let prep_steps = 254

let move_steps = function
  | Walk leg | Ride leg -> leg.tiles
  | Leave_house | Mount_bike -> 0

let steps moves = List.fold_left (fun n m -> n + move_steps m) 0 moves
let house_steps = steps house_exit

(* Door legs, then laps, until [left] is used up at a leg's end. [lap] is not
   empty and every leg takes a step or more, so this ends. *)
let ride_legs n =
  let rec go acc left = function
    | _ when left = 0 -> Ok (List.rev acc)
    | [] -> go acc left lap
    | leg :: _ when leg.tiles > left ->
        Error
          (Printf.sprintf "no leg of the loop ends %d steps from the door" n)
    | leg :: rest -> go (leg :: acc) (left - leg.tiles) rest
  in
  if n < 0 then Error (Printf.sprintf "%d steps from the door" n)
  else go [] n door_legs

let route ~steps =
  ride_legs (steps - house_steps)
  |> Result.map (fun legs ->
         house_exit @ (Mount_bike :: List.map (fun l -> Ride l) legs))

let rec drop n = function
  | _ :: rest when n > 0 -> drop (n - 1) rest
  | legs -> legs

let route_on ~from ~steps =
  let ( let* ) = Result.bind in
  let* before = ride_legs (from - house_steps) in
  let* all = ride_legs (steps - house_steps) in
  if steps <= from then
    Error (Printf.sprintf "%d steps is not past %d" steps from)
  else Ok (List.map (fun l -> Ride l) (drop (List.length before) all))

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
  walk : leg -> unit;
  leave_house : unit -> bool;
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

let no_bike =
  "SELECT showed a box, not the bike: register the Bicycle on SELECT"

let do_move g ~steps_before = function
  | Walk leg ->
      g.walk leg;
      Ok None
  | Leave_house -> if g.leave_house () then Ok None else Error no_door_fade
  | Mount_bike -> if g.mount_bike () then Ok None else Error no_bike
  | Ride leg -> Ok (Option.bind (g.ride leg) (report_box g ~steps_before leg))

let move_name = function
  | Walk leg -> "walk " ^ describe leg
  | Ride leg -> "ride " ^ describe leg
  | Leave_house -> "out of the house"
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

(* Live timings, in ms. A wall leg is held [wall_extra_tiles] past its last
   tile, plus a turn; the bike's tile time is stretched by half, as its speed
   on the console is not measured. *)
let wall_extra_tiles = 2
let turn_ms = 300
let leg_release_ms = 300

(* On foot, a wall leg's last bump still runs this long after the release: a
   turn tap sent sooner (300 ms) walked a tile on the console. *)
let foot_settle_ms = 1000
let box_clear_ms = 1500
let walk_tile_ms = Grid_maps.Move_mechanics.frlg.walk.tile.across_ms

let bike_tile_ms =
  match Grid_maps.Move_mechanics.frlg.bike with
  | Some bike -> bike.tile.across_ms * 3 / 2
  | None -> walk_tile_ms

let wall_hold ?(cooldown_ms = leg_release_ms) ~tile_ms leg =
  M.hold
    ~hold_ms:((tile_ms * (leg.tiles + wall_extra_tiles)) + turn_ms)
    ~cooldown_ms (M.dpad leg.direction)

let foot_tap direction =
  let tap = Grid_maps.Move_mechanics.frlg.walk.tap in
  M.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms (M.dpad direction)

(* A leg not to a wall: a turn, then a tap a tile. *)
let tapped_leg leg =
  Frlg_overworld.Route_legs.turn_tap leg.direction
  @ List.init leg.tiles (fun _ -> foot_tap leg.direction)

let submit commands = ignore (Effects.submit commands : Wire.batch_done)

let live_walk leg =
  submit
    (if leg.to_wall then
       [ wall_hold ~cooldown_ms:foot_settle_ms ~tile_ms:walk_tile_ms leg ]
     else tapped_leg leg)

(* Down off the mat: the door's fade must start within [leave.hold_ms] and
   [leave.fade_late_ms] after; then the fade-in and the door's step out, as
   {!Egg_presses.leave_day_care}. *)
type leave_waits = { hold_ms : int; fade_late_ms : int; settle_ms : int }

let leave = { hold_ms = 1000; fade_late_ms = 500; settle_ms = 3000 }

let fade_seen () =
  match
    Effects.race
      [ M.hold ~hold_ms:leave.hold_ms ~cooldown_ms:0 Wire.Down ]
      ~stop:Frlg_overworld.Warp_wait.faded
  with
  | Effects.Stopped _ -> true
  | Finished _ -> (
      match
        Effects.await ~timeout_ms:leave.fade_late_ms
          Frlg_overworld.Warp_wait.faded
      with
      | Holds _ -> true
      | Timeout -> false)

let leave_house () =
  let faded = Effects.with_probes Frlg_readers.Screen_facts.probes fade_seen in
  if faded then
    ignore (Effects.await ~timeout_ms:leave.settle_ms (fun _ -> false));
  faded

type select_waits = { hold_ms : int; mount_ms : int; box_ms : int }

(* A box after SELECT (OAK's "This isn't the time to use that!") means
   another item is registered: the legs would be walked, at the bike's
   timings. *)
let select = { hold_ms = 200; mount_ms = 1000; box_ms = 500 }

let select_mounts () =
  submit
    [ M.hold ~hold_ms:select.hold_ms ~cooldown_ms:select.mount_ms Wire.Select ];
  Effects.await ~timeout_ms:select.box_ms Frlg_readers.Dialog.dialog_up
  = Effects.Timeout

let mount_bike () = Effects.with_probes Frlg_readers.Dialog.probes select_mounts
let ride_hold leg = [ wall_hold ~tile_ms:bike_tile_ms leg ]
let after_roll = ride_hold roll_leg

(* A box left up after a hold (a sign read on a bump into its wall, as the
   Pokemon Center's on an earlier loop) is cleared, or the next leg's hold would not move the player. *)
let box_check_ms = 300

let clear_late_box () =
  match
    Effects.await ~timeout_ms:box_check_ms Frlg_readers.Dialog.dialog_up
  with
  | Holds _ -> M.mash Wire.B box_clear_ms
  | Timeout -> ()

(* The leg raced against a box: once one shows, B clears it and the leg is held
   to its wall again. *)
let race_ride leg =
  let start = Effects.now () in
  match Effects.race (ride_hold leg) ~stop:Frlg_readers.Dialog.dialog_up with
  | Effects.Finished _ ->
      clear_late_box ();
      None
  | Stopped _ ->
      let elapsed = Effects.now () -. start in
      let tiles_in = int_of_float elapsed / bike_tile_ms in
      M.mash Wire.B box_clear_ms;
      submit (ride_hold leg);
      clear_late_box ();
      Some (min leg.tiles tiles_in)

let ride leg =
  Effects.with_probes Frlg_readers.Dialog.probes (fun () -> race_ride leg)

let live_game_steps ~log =
  { walk = live_walk; leave_house; mount_bike; ride; log }

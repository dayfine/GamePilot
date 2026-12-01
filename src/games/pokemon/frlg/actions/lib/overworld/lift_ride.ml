module D = Grid_geometry.Direction
module M = Menu_input
module L = Room_legs

type lift = Rocket_hideout | Dept_store
type ride = { lift : lift; from : int; to_ : int }

let menu = function
  | Rocket_hideout -> [ "B1F"; "B2F"; "B4F"; "EXIT" ]
  | Dept_store -> [ "5F"; "4F"; "3F"; "2F"; "1F"; "EXIT" ]

let below_door map (tile : Grid_geometry.Tile_pos.t) : Pokemon_engine.Pose.grid
    =
  { map; tiles = [ tile ]; facing = Some D.South }

(* RocketHideout_Elevator's setdynamicwarp lands on each floor's lift door,
   B1F (24, 25), B2F (28, 16), B4F (20, 23); the store's on (6, 1) of every
   floor. The game walks the player a tile south off it. *)
let hideout_exits =
  [
    below_door "RocketHideout_B1F" { x = 24; y = 26 };
    below_door "RocketHideout_B2F" { x = 28; y = 17 };
    below_door "RocketHideout_B4F" { x = 20; y = 24 };
  ]

let store_floor floor =
  below_door ("CeladonCity_DepartmentStore_" ^ floor) { x = 6; y = 2 }

let exits = function
  | Rocket_hideout -> hideout_exits
  | Dept_store -> List.map store_floor [ "5F"; "4F"; "3F"; "2F"; "1F" ]

(* The row of [floor] on the lift's menu, if it is a floor (not EXIT). *)
let floor_row lift floor =
  let rows = menu lift in
  let floors = List.filteri (fun i _ -> i + 1 < List.length rows) rows in
  List.find_index (String.equal floor) floors

let ride_of_floors ~from ~to_ =
  List.find_map
    (fun lift ->
      match (floor_row lift from, floor_row lift to_) with
      | Some from, Some to_ -> Some { lift; from; to_ }
      | _ -> None)
    [ Rocket_hideout; Dept_store ]

let where = "lift_floor: "

(* ["to"] is read before ["from"], as the decoder that raised read them. *)
let floors_of_args args =
  let ( let* ) = Json_field.( let* ) in
  let* to_ = Json_field.string ~where "to" args in
  let* from = Json_field.string ~where "from" args in
  match ride_of_floors ~from ~to_ with
  | Some ride -> Ok ride
  | None -> Error (Printf.sprintf "%sno lift has both %s and %s" where from to_)

let ride_of_args args =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
    (floors_of_args args)

type presses = { direction : D.t; count : int }

(* Up to three rows a multichoice does not wrap. *)
let max_rows_without_wrap = 3

let menu_presses ride =
  let entries = List.length (menu ride.lift) in
  let down = (ride.to_ + entries - ride.from) mod entries in
  let up = (ride.from + entries - ride.to_) mod entries in
  if entries <= max_rows_without_wrap then
    if ride.to_ >= ride.from then
      { direction = D.South; count = ride.to_ - ride.from }
    else { direction = D.North; count = ride.from - ride.to_ }
  else if down <= up then { direction = D.South; count = down }
  else { direction = D.North; count = up }

let arrival ride : Pokemon_engine.Pose.observed =
  let exit = List.nth (exits ride.lift) ride.to_ in
  { at_map = exit.map; at_tile = List.hd exit.tiles; faces = exit.facing }

(* From below the floor's lift door (facing north) through it onto the lift's
   arrival tile (2, 5), up to below the panel at (0, 3), facing it. *)
let lift_in_legs =
  [
    L.leg ~warp:Fade D.North 1; L.leg D.North 2; L.leg D.West 2; L.leg D.North 0;
  ]

(* From below the panel, into the west wall, down and back to the arrival
   tile, and south off it: the floor picked. *)
let lift_out_legs =
  [ L.leg D.West 4; L.leg D.South 2; L.leg D.East 2; L.leg ~warp:Dim D.South 1 ]

(* As the fork's: a message and its menu take this long to show on fast text,
   before the menu takes the D-pad (LIFT_MENU_WAIT, not measured). *)
let lift_menu_wait_ms = 1500

(* After A on the floor (pbf_press_button(A, 160ms, 800ms)). *)
let floor_pick_wait_ms = 800

let pick_floor ~log ride =
  let rows = Array.of_list (menu ride.lift) in
  let { direction; count } = menu_presses ride in
  log
    (Printf.sprintf "Story: lift from %s to %s: %d press(es) %s."
       rows.(ride.from) rows.(ride.to_) count (D.name direction));
  M.press Wire.A ~cooldown_ms:lift_menu_wait_ms;
  M.taps (M.dpad direction) count;
  M.press Wire.A ~cooldown_ms:floor_pick_wait_ms;
  (* B during the ride does nothing; the menu took the A. *)
  M.settle_back ~label:"lift ride" ~log

let ride ~log ride =
  let facing = ref D.North in
  List.iter (L.walk_leg ~log facing) lift_in_legs;
  pick_floor ~log ride;
  facing := D.North;
  List.iter (L.walk_leg ~log facing) lift_out_legs

let dim_warp_change = L.dim_warp_change

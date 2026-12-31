module D = Grid_geometry.Direction
module R = Checkpoints_expand.Place_routes

type lift = Rocket_hideout | Dept_store

type stop = {
  lift : lift;
  floor : string;
  map : string;
  door : R.spot;
  exit : R.spot;
}

let stop lift floor map tile =
  let spot facing : R.spot = { map; tile; facing = Some facing } in
  { lift; floor; map; door = spot D.North; exit = spot D.South }

(* RocketHideout_Elevator's setdynamicwarp lands on each floor's lift door,
   B1F (24, 25), B2F (28, 16), B4F (20, 23); the store's on (6, 1) of every
   floor. The game walks the player a tile south off it. *)
let hideout floor tile =
  stop Rocket_hideout floor ("RocketHideout_" ^ floor) tile

let hideout_b1f = hideout "B1F" { x = 24; y = 26 }

let hideout_stops =
  [
    hideout_b1f;
    hideout "B2F" { x = 28; y = 17 };
    hideout "B4F" { x = 20; y = 24 };
  ]

let store floor =
  stop Dept_store floor
    ("CeladonCity_DepartmentStore_" ^ floor)
    { x = 6; y = 2 }

let store_1f = store "1F"
let store_stops = List.map store [ "5F"; "4F"; "3F"; "2F" ] @ [ store_1f ]

let stops = function
  | Rocket_hideout -> hideout_stops
  | Dept_store -> store_stops

let menu lift = List.map (fun s -> s.floor) (stops lift) @ [ "EXIT" ]

let exit_pose (s : stop) : Pokemon_engine.Pose.grid =
  { map = s.exit.map; tiles = [ s.exit.tile ]; facing = s.exit.facing }

let exits lift = List.map exit_pose (stops lift)
let all = store_stops @ hideout_stops
let of_map map = List.find_opt (fun s -> s.map = map) all
let way_out = function Dept_store -> store_1f | Rocket_hideout -> hideout_b1f

let lift_floor from to_ =
  [
    ("kind", `String "game_action");
    ("action", `String "lift_floor");
    ("args", `Assoc [ ("from", `String from.floor); ("to", `String to_.floor) ]);
  ]

let lift_ride from to_ : R.ride option =
  let why = Printf.sprintf "ride the lift from %s to %s" from.floor to_.floor in
  if from.floor = to_.floor then None
  else
    Some
      {
        start = from.door;
        event = lift_floor from to_;
        suffix = "lift";
        why;
        arrival = to_.exit;
      }

let ride ~(at : R.spot) (target : R.spot) =
  let off s = way_out s.lift in
  match (of_map at.map, of_map target.map) with
  | None, None -> Ok None
  | Some from, None -> Ok (lift_ride from (off from))
  | None, Some to_ -> Ok (lift_ride (off to_) to_)
  | Some from, Some to_ when from.lift = to_.lift -> Ok (lift_ride from to_)
  | Some from, Some to_ ->
      Error
        (Printf.sprintf "the walk from %s to %s crosses two lifts." from.map
           to_.map)

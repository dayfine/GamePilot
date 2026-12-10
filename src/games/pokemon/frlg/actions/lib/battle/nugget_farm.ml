open Checkpoint_state
open Checkpoint_walks
module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type request = { count : int; nurse : Pokemon_engine.Pose.grid }

let int_or ~where ~default key args =
  match J.find key args with
  | None | Some `Null -> Ok default
  | Some (`Int n) -> Ok n
  | Some _ -> Error (where ^ key ^ " must be an integer")

let default_count = 10

let decode args =
  let where = "nugget_farm." in
  let* count = int_or ~where ~default:default_count "count" args in
  let* nurse_obj = J.object_opt ~where "nurse" args in
  let* nurse =
    match nurse_obj with
    | None -> Error "nugget_farm.nurse is missing"
    | Some obj -> Story_grind.decode_grid_pose ~where:"nugget_farm.nurse." obj
  in
  Ok { count; nurse }

let approach : Pokemon_engine.Pose.grid =
  {
    map = "Route24";
    tiles = [ { Grid_geometry.Tile_pos.x = 11; y = 16 } ];
    facing = Some Grid_geometry.Direction.North;
  }

let observed_of_grid (pose : Pokemon_engine.Pose.grid) :
    Pokemon_engine.Pose.observed =
  { at_map = pose.map; at_tile = List.hd pose.tiles; faces = pose.facing }

let lose_script =
  Pokemon_battle.Battle_script.make ~use_next:false
    (Attack { slots = [ 1; 0; 2; 3 ]; target = Default; backups = [] })

let one_round t event ~log nurse i total =
  log (Printf.sprintf "Nugget farm: round %d/%d." i total);
  let* () = walk_to ~gait:Frlg_overworld.Route_legs.Walking t approach in
  let* () = step t event Grid_geometry.Direction.North in
  let* () =
    Scene_battle.play ~script:lose_script ~log
      ~fight:(Checkpoint_battles.battle t)
      ~may_lose:true ()
  in
  let* () = Menu_input.run (Overworld_return.mash_until_overworld ~log) in
  t.at <- Some (observed_of_grid nurse);
  Ok ()

let run_rounds t event req =
  let log = t.config.log in
  let rec loop i =
    if i > req.count then (
      t.at <- Some (observed_of_grid req.nurse);
      Ok ())
    else
      let* () = one_round t event ~log req.nurse i req.count in
      loop (i + 1)
  in
  loop 1

let run t event args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req -> run_rounds t event req

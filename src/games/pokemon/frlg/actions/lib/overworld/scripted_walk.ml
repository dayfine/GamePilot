open Frlg_overworld
module J = Json_field
module M = Menu_input

type step = {
  direction : Grid_geometry.Direction.t;
  tiles : int;
  warp : bool;
  warp_settle_ms : int;
}

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
  walk_tile : Grid_geometry.Direction.t -> unit;
  wait_warp : int -> unit;
}

let ( let* ) = J.( let* )
let default_warp_settle_ms = 1500

let decode_step ~where args : (step, string) result =
  let* direction = Grid_maps.Grid_field.direction ~where "direction" args in
  let* tiles = J.int ~where "tiles" args in
  let* warp = J.bool_or ~where ~default:false "warp" args in
  let* warp_settle_ms =
    if J.has "warp_settle_ms" args then J.int ~where "warp_settle_ms" args
    else Ok default_warp_settle_ms
  in
  if tiles < 1 then J.error "%stiles is %d, not 1 or more." where tiles
  else if warp_settle_ms < 0 then
    J.error "%swarp_settle_ms is %d, not 0 or more." where warp_settle_ms
  else Ok { direction; tiles; warp; warp_settle_ms }

let steps_field ~where name args = J.records ~where name args decode_step

let decode_steps ~where args =
  let* steps = steps_field ~where "steps" args in
  if steps = [] then J.error "%ssteps is empty: name one step or more." where
  else Ok steps

let steps_of_args args =
  Action_args.decode ~action:"scripted_walk" decode_steps args

let rec repeat_walk walk_tile direction n =
  if n > 0 then (
    walk_tile direction;
    repeat_walk walk_tile direction (n - 1))

let describe (s : step) =
  Printf.sprintf "%s %d%s"
    (Grid_geometry.Direction.name s.direction)
    s.tiles
    (if s.warp then " (warp)" else "")

let rec walk ~log (g : game_steps) ~facing = function
  | [] -> ()
  | s :: rest ->
      log ("Walk: " ^ describe s);
      if facing <> Some s.direction then g.turn s.direction;
      repeat_walk g.walk_tile s.direction s.tiles;
      if s.warp then g.wait_warp s.warp_settle_ms;
      walk ~log g ~facing:(Some s.direction) rest

let walk_tile direction =
  let tap = Grid_maps.Move_mechanics.frlg.walk.tap in
  ignore
    (Effects.submit
       [
         M.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms
           (M.dpad direction);
       ])

let wait_warp settle_ms =
  ignore (Effects.await ~timeout_ms:settle_ms (fun _ -> false))

let checkpoint_game_steps : game_steps =
  {
    turn = (fun d -> ignore (Effects.submit (Route_legs.turn_tap d)));
    walk_tile;
    wait_warp;
  }

let walk_steps (t : Checkpoint_state.t) steps =
  let facing = Option.bind t.at (fun at -> at.faces) in
  walk ~log:t.config.log checkpoint_game_steps ~facing steps

let run t (_ : Pokemon_engine.Plan.event) args =
  Result.map (walk_steps t) (steps_of_args args)

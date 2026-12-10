open Grid_maps
open Grid_geometry

let step_leg (at : Route_walk.at) direction
    (s : Connected_maps.place Grid_planning.Leg.step) :
    Connected_maps.place Grid_planning.Leg.t =
  {
    kind = Walk { tiles = 1; to_wall = false };
    direction;
    warps = s.warped;
    wild = s.wild;
    facing_after = s.facing;
    start = at.place;
    finish = s.next;
  }

let step_failed fmt =
  Printf.ksprintf
    (fun s -> Error (Pokemon_engine.Failure.cause "step_unsupported" s))
    fmt

(* The hold for one tile at a walk, a turn tap first if the player faces
   another way; nothing is watched, so a scene's text is left to the plan. *)
let hold_tiles direction ~turn_first ~tile_ms ~tiles =
  let turn = if turn_first then Route_legs.turn_tap direction else [] in
  ignore
    (Effects.submit
       (turn @ Route_legs.mover ~running:false direction (tile_ms * tiles)))

let hold_step (spec : Grid_walker.Leg_spec.t) ~turn_first =
  hold_tiles spec.direction ~turn_first ~tile_ms:spec.tile_ms ~tiles:spec.tiles

let blind_walk_tile_ms = 267

let blind_step (t : Route_walk.t) (at : Route_walk.at) direction =
  let next = { at.place with tile = Tile_pos.next at.place.tile direction } in
  let turn_first = at.facing <> Some direction in
  t.log
    ("Step: " ^ Direction.name direction ^ " (blind 1 tile, nothing watched).");
  hold_tiles direction ~turn_first ~tile_ms:blind_walk_tile_ms ~tiles:1;
  Ok { Route_walk.place = next; facing = Some direction }

let planned_step (t : Route_walk.t) (at : Route_walk.at) direction s =
  let name = Direction.name direction in
  match
    Route_legs.move_of t.world Walking ~facing:at.facing
      (step_leg at direction s)
  with
  | Ok (Hold { spec; turn_first; _ }) ->
      t.log ("Step: " ^ name ^ ", nothing watched.");
      hold_step spec ~turn_first;
      Ok { Route_walk.place = s.next; facing = Some s.facing }
  | Ok (Turn _ | Tap_steps _) ->
      step_failed "the step %s is a turn or bike tap" name
  | Error e -> step_failed "%s" e

let step (t : Route_walk.t) (at : Route_walk.at) direction =
  match Frlg_steps.press t.world at.place direction with
  | None -> blind_step t at direction
  | Some s -> planned_step t at direction s

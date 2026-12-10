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

let hold_step_watching_fade (t : Route_walk.t) (spec : Grid_walker.Leg_spec.t)
    ~turn_first =
  if turn_first then
    ignore (Effects.submit (Route_legs.turn_tap spec.direction));
  let fade = Grid_walker.Watch_along.create Warp_wait.faded in
  let walker : Grid_walker.Leg_walker.t =
    {
      mover = Route_legs.mover ~running:false;
      interrupts = [];
      log = t.log;
      tracer = None;
    }
  in
  ignore (Grid_walker.Leg_walker.walk_leg ~hold_watchers:[ fade ] walker spec);
  fade

let wait_step_warp (t : Route_walk.t) (at : Route_walk.at)
    (s : Connected_maps.place Grid_planning.Leg.step) fade =
  let from_map = (Connected_maps.map t.world.maps at.place.map).name in
  let to_map = (Connected_maps.map t.world.maps s.next.map).name in
  let preview = Map_previews.on_warp ~from_map ~to_map in
  (* Same-map warps (teleport pads in Silph Co. and Saffron Gym) play a
     spin-down animation after the fade-in; treat them like door step-out so
     the next leg does not start while input is still locked. *)
  let steps_out =
    from_map = to_map || Frlg_steps.walked_out_onto t.world s.next
  in
  Warp_wait.wait_out ~log:t.log fade ~preview ~steps_out

let run_hold_step (t : Route_walk.t) (at : Route_walk.at)
    (s : Connected_maps.place Grid_planning.Leg.step) spec ~turn_first ~name =
  let same_map_warp = s.warped && at.place.map = s.next.map in
  let suffix =
    if same_map_warp then " (teleport warp)." else ", nothing watched."
  in
  t.log ("Step: " ^ name ^ suffix);
  let finish = { Route_walk.place = s.next; facing = Some s.facing } in
  if same_map_warp then
    Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
        let fade = hold_step_watching_fade t spec ~turn_first in
        Result.map (fun () -> finish) (wait_step_warp t at s fade))
  else (
    hold_step spec ~turn_first;
    Ok finish)

let planned_step (t : Route_walk.t) (at : Route_walk.at) direction s =
  let name = Direction.name direction in
  match
    Route_legs.move_of t.world Walking ~facing:at.facing
      (step_leg at direction s)
  with
  | Ok (Hold { spec; turn_first; _ }) ->
      run_hold_step t at s spec ~turn_first ~name
  | Ok (Turn _ | Tap_steps _) ->
      step_failed "the step %s is a turn or bike tap" name
  | Error e -> step_failed "%s" e

let step (t : Route_walk.t) (at : Route_walk.at) direction =
  match Frlg_steps.press t.world at.place direction with
  | None -> blind_step t at direction
  | Some s -> planned_step t at direction s

open Frlg_overworld
open Checkpoint_state
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type timings = {
  turn_ms : int;
  turn_settle_ms : int;
  hold_ms : int;
  pause_ms : int;
  spin_tile_ms : int;
  spin_settle_ms : int;
}

let timings =
  {
    turn_ms = 25;
    turn_settle_ms = 150;
    hold_ms = 100;
    pause_ms = 260;
    spin_tile_ms = 133;
    spin_settle_ms = 500;
  }

(* A tap into a wall walks the player in place for 32 frames, 536 ms
   (PlayerNotOnBikeCollide, src/field_player_avatar.c). A press another way in
   that time does not turn the player: it cuts the bump short and steps a tile
   (TryInterruptObjectEventSpecialAnim). So the press after a leg starts at
   least this long after the leg's last tap did. *)
let clear_of_bump_ms = 650
let max_spin_tiles = 50
let no_position = Failure.cause "position_unknown" "no position to walk from"

let dpad_of : Grid_geometry.Direction.t -> Wire.button = function
  | North -> Up
  | South -> Down
  | East -> Right
  | West -> Left

let arrived t (ended : Route_walk.at) =
  t.at <- Some (Route_target.observed_of t.world ended.place ended.facing)

let spin_tile_passable (map : Grid_maps.Map_data.t) pos =
  let has_obj =
    List.exists
      (fun (o : Grid_maps.Map_features.map_object) ->
        Grid_geometry.Tile_pos.equal o.object_pos pos)
      map.objects
  in
  if has_obj then false
  else
    match Grid_maps.Grid.find map.tiles pos with
    | Some (Open | Tall_grass | Stop_spin | Spin _) -> true
    | _ -> false

let slide_spin (map : Grid_maps.Map_data.t) start_pos start_dir =
  let rec go pos dir slid =
    if slid >= max_spin_tiles then (pos, dir, slid)
    else
      let next = Grid_geometry.Tile_pos.next pos dir in
      if not (spin_tile_passable map next) then (pos, dir, slid)
      else
        match Grid_maps.Grid.find map.tiles next with
        | Some Stop_spin -> (next, dir, slid + 1)
        | Some (Spin d') -> go next d' (slid + 1)
        | _ -> go next dir (slid + 1)
  in
  go start_pos start_dir 0

let turn_cmd facing direction =
  if facing <> Some direction then
    [
      Wire.press ~hold_ms:timings.turn_ms ~cooldown_ms:timings.turn_settle_ms
        [ dpad_of direction ];
    ]
  else []

let tap_one_tile t (at : Pokemon_engine.Pose.observed) direction =
  let* place =
    Route_target.place_of t.world at
    |> Result.map_error (Failure.cause ~repeats:true "no_route")
  in
  let cmds =
    turn_cmd at.faces direction
    @ Route_legs.mover ~running:false direction timings.hold_ms
  in
  ignore (Effects.submit cmds);
  let next_place =
    match Frlg_steps.press t.world place direction with
    | Some s -> s.next
    | None ->
        { place with tile = Grid_geometry.Tile_pos.next place.tile direction }
  in
  Ok { Route_walk.place = next_place; facing = Some direction }

let settle_spin t map (ended : Route_walk.at) spin_dir =
  let stop_tile, final_dir, slid = slide_spin map ended.place.tile spin_dir in
  let wait_ms = (timings.spin_tile_ms * slid) + timings.spin_settle_ms in
  t.config.log
    (Printf.sprintf "Tap spin: slid %d tile(s) to %s." slid
       (Grid_geometry.Tile_pos.to_string stop_tile));
  ignore (Effects.submit [ Wire.Wait { wait_ms } ]);
  let landed =
    {
      Route_walk.place = { ended.place with tile = stop_tile };
      facing = Some final_dir;
    }
  in
  arrived t landed;
  Route_target.observed_of t.world landed.place landed.facing

let settle_after_tap t (ended : Route_walk.at) =
  let map = Grid_maps.Connected_maps.map t.world.maps ended.place.map in
  match Grid_maps.Grid.find map.tiles ended.place.tile with
  | Some (Spin spin_dir) -> settle_spin t map ended spin_dir
  | _ ->
      arrived t ended;
      ignore (Effects.submit [ Wire.Wait { wait_ms = timings.pause_ms } ]);
      Route_target.observed_of t.world ended.place ended.facing

let dismiss_dialog_ms = 500
let dismiss_hold_ms = 120

let dialog_showing () =
  match Effects.read () with
  | Some m -> Frlg_readers.Dialog.dialog_up m
  | None -> false

let dismiss_dialog t =
  t.config.log "Tap: dismissing unexpected dialog (e.g. Repel wore off).";
  let press_b =
    Wire.press ~hold_ms:dismiss_hold_ms ~cooldown_ms:dismiss_dialog_ms
      [ Wire.B ]
  in
  ignore (Effects.submit [ press_b; press_b ])

let rec step_n t direction n at =
  if n <= 0 then Ok at
  else
    let* ended = tap_one_tile t at direction in
    let next = settle_after_tap t ended in
    if dialog_showing () then (
      dismiss_dialog t;
      step_n t direction n at)
    else step_n t direction (n - 1) next

(* Waited after every leg, not only one known to end at a wall: the reckoned
   tile is not proof, as a leg may have taps to spare for the wall to stop. The
   last leg's wait clears the turn of whatever walks next. *)
let wait_out_bump () =
  let since_tap_ms =
    timings.hold_ms + Route_legs.step_release_ms + timings.pause_ms
  in
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = clear_of_bump_ms - since_tap_ms } ])

let rec walk_legs_from t at = function
  | [] -> Ok ()
  | (leg : Pokemon_engine.Pokemon_action.leg) :: rest ->
      let* next = step_n t leg.direction leg.tiles at in
      wait_out_bump ();
      walk_legs_from t next rest

let walk_legs t legs =
  let* at = Option.to_result ~none:no_position t.at in
  Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
      walk_legs_from t at legs)

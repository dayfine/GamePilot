open Frlg_overworld
module Failure = Pokemon_engine.Failure

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
  step : Grid_geometry.Direction.t -> unit;
}

let direction_of_args args =
  Action_args.decode ~action:"surf_off"
    (fun ~where a -> Grid_maps.Grid_field.direction ~where "direction" a)
    args

(* Back to face the water: the shore's place faces it, and the walk on plans
   from that pose (a turn tap toward a way already faced would step). *)
let step_off steps ~facing direction =
  if facing <> Some direction then steps.turn direction;
  steps.step direction;
  steps.turn (Grid_geometry.Direction.opposite direction)

let step_off_wait_ms = Surf_tiles.step_off_ms
let turn d = ignore (Effects.submit (Route_legs.turn_tap d))

let step d =
  let hold = Route_legs.mover ~running:false d 1 in
  ignore (Effects.submit (hold @ [ Wire.Wait { wait_ms = step_off_wait_ms } ]))

let checkpoint_game_steps (_ : Checkpoint_state.t) = { turn; step }

let undeclared =
  Failure.cause ~repeats:true "bad_args"
    "surf_off: declared_after is required: the shore it steps onto"

let run (t : Checkpoint_state.t) (event : Pokemon_engine.Plan.event) args =
  match (direction_of_args args, event.declared_after) with
  | (Error _ as e), _ -> e
  | Ok _, None -> Error undeclared
  | Ok direction, Some _ ->
      t.config.log
        ("Surf off: one step "
        ^ Grid_geometry.Direction.name direction
        ^ " onto the shore.");
      let facing = Option.bind t.at (fun at -> at.faces) in
      step_off (checkpoint_game_steps t) ~facing direction;
      Ok ()

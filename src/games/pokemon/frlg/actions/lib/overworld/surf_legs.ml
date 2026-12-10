open Frlg_overworld
module J = Json_field
module Failure = Pokemon_engine.Failure

type leg = Water_legs.leg

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
  hold_to_wall : leg -> (unit, Failure.cause) result;
}

let ( let* ) = J.( let* )

let leg ~where args : (leg, string) result =
  let* tiles = J.int ~where "tiles" args in
  let* direction = Grid_maps.Grid_field.direction ~where "direction" args in
  if tiles < 1 then J.error "%stiles is %d, not 1 or more." where tiles
  else Ok { Water_legs.direction; tiles }

let legs ~where args =
  let* legs = J.records ~where "legs" args leg in
  if legs = [] then J.error "%slegs is empty: name one leg or more." where
  else Ok legs

let legs_of_args args = Action_args.decode ~action:"surf_legs" legs args

let rec cross ~log steps ~facing = function
  | [] -> Ok ()
  | (leg : leg) :: rest ->
      if facing <> Some leg.direction then steps.turn leg.direction;
      log ("Surf: hold " ^ Water_legs.to_string leg ^ " to the wall.");
      Result.bind (steps.hold_to_wall leg) (fun () ->
          cross ~log steps ~facing:(Some leg.direction) rest)

let checkpoint_game_steps (t : Checkpoint_state.t) =
  let log = t.config.log in
  {
    turn = (fun d -> ignore (Effects.submit (Route_legs.turn_tap d)));
    hold_to_wall =
      Water_legs.hold_to_wall
        ~delays:(Checkpoint_state.walk_delays t)
        ~flee:t.config.flee ~log;
  }

let undeclared =
  Failure.cause ~repeats:true "bad_args"
    "surf_legs: declared_after is required: where the crossing ends"

let run (t : Checkpoint_state.t) (event : Pokemon_engine.Plan.event) args =
  match (legs_of_args args, event.declared_after) with
  | (Error _ as e), _ -> e
  | Ok _, None -> Error undeclared
  | Ok legs, Some _ ->
      let facing = Option.bind t.at (fun at -> at.faces) in
      cross ~log:t.config.log (checkpoint_game_steps t) ~facing legs

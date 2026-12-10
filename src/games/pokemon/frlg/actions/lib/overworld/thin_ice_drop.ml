open Frlg_overworld
module D = Grid_geometry.Direction
module Failure = Pokemon_engine.Failure

type game_steps = {
  turn : D.t -> unit;
  step : D.t -> unit;
  wait_fall : unit -> (unit, Failure.cause) result;
}

let direction_of_args args =
  Action_args.decode ~action:"thin_ice_drop"
    (fun ~where a -> Grid_maps.Grid_field.direction ~where "direction" a)
    args

(* A step that way, turned first unless the player faces it: a tap toward
   another way only turns them. *)
let step_facing steps ~facing d =
  if facing <> Some d then steps.turn d;
  steps.step d

let drop steps ~facing d =
  step_facing steps ~facing d;
  step_facing steps ~facing:(Some d) (D.opposite d);
  step_facing steps ~facing:(Some (D.opposite d)) d;
  steps.wait_fall ()

let fall_settle_ms = 1000
let turn d = ignore (Effects.submit (Route_legs.turn_tap d))

let step d =
  let tap = Grid_maps.Move_mechanics.frlg.walk.tap in
  ignore
    (Effects.submit
       [
         Menu_input.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms
           (Menu_input.dpad d);
       ])

(* The fall's fade, watched from now: the warp comes about 1.4 s after the
   breaking step (4 frames, then the script's 20 and 60), inside
   {!Warp_wait.warp_fade_timeout_ms}. *)
let wait_fall ~log () =
  let fade = Grid_walker.Watch_along.create Warp_wait.faded in
  Result.map
    (fun () ->
      ignore (Effects.await ~timeout_ms:fall_settle_ms (fun _ -> false)))
    (Warp_wait.wait_out ~log fade ~preview:false ~steps_out:false)

let checkpoint_game_steps (t : Checkpoint_state.t) =
  { turn; step; wait_fall = wait_fall ~log:t.config.log }

let undeclared =
  Failure.cause ~repeats:true "bad_args"
    "thin_ice_drop: declared_after is required: the tile on the floor below"

let run (t : Checkpoint_state.t) (event : Pokemon_engine.Plan.event) args =
  match (direction_of_args args, event.declared_after) with
  | (Error _ as e), _ -> e
  | Ok _, None -> Error undeclared
  | Ok direction, Some _ ->
      t.config.log
        ("Thin ice: onto it " ^ D.name direction ^ ", back, and onto it again.");
      let facing = Option.bind t.at (fun at -> at.faces) in
      drop (checkpoint_game_steps t) ~facing direction

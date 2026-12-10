(* A on the falls asks "It's a large waterfall. Would you like to use
   WATERFALL?" (data/scripts/field_moves.inc); YES, "<mon> used WATERFALL.",
   the member's picture, and Task_UseWaterfall (src/field_effect.c) walks the
   player north at a slow walk while the tile reached is still falls. The game
   asks only a player surfing north with the Volcano Badge and a member knowing
   Waterfall (GetInteractedWaterScript, src/field_control_avatar.c); otherwise
   it says "A wall of water is crashing down with a mighty roar.", and a step
   onto the falls is pushed back south (ForcedMovement_PushedSouthByCurrent). *)

open Frlg_overworld
module D = Grid_geometry.Direction
module Failure = Pokemon_engine.Failure
module M = Menu_input

type game_steps = {
  turn : D.t -> unit;
  climb : unit -> (unit, Failure.cause) result;
}

let climb_falls steps ~facing =
  if facing <> Some D.North then steps.turn D.North;
  steps.climb ()

(* After YES, "<mon> used WATERFALL." and its A: once the box closes, YES was
   taken and the field effect runs. The talk settle after it waits out the
   climb, while the screen scrolls, until the player stands above the falls. *)
let climb_started m = not (Frlg_readers.Dialog.dialog_up m)

let climb_on_screen ~log () =
  M.run (fun () ->
      M.press Wire.A;
      M.answer_yes ~code:"waterfall_no_prompt" ~taken:climb_started
        "the falls' Waterfall question";
      M.settle_back ~label:"waterfall" ~log)

let turn d = ignore (Effects.submit (Route_legs.turn_tap d))

let checkpoint_game_steps (t : Checkpoint_state.t) =
  { turn; climb = climb_on_screen ~log:t.config.log }

let undeclared =
  Failure.cause ~repeats:true "bad_args"
    "waterfall: declared_after is required: the tile above the falls"

let run (t : Checkpoint_state.t) (event : Pokemon_engine.Plan.event) _args =
  match event.declared_after with
  | None -> Error undeclared
  | Some _ ->
      t.config.log "Waterfall: up the falls.";
      let facing = Option.bind t.at (fun at -> at.faces) in
      climb_falls (checkpoint_game_steps t) ~facing

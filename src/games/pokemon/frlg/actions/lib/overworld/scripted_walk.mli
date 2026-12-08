(** The ["scripted_walk"] game action: a sequence of counted walk steps in a
    room not modelled in PokemonSimulation (e.g. Fuchsia City's Fishing Guru
    house). GamePilot's own; no C++ counterpart. *)

(** One directional leg of counted single-tile walk taps, optionally followed by
    a room-transition fade wait. *)
type step = {
  direction : Grid_geometry.Direction.t;
  tiles : int;
  warp : bool;
}

(** Primitives {!walk} uses to drive the overworld (real effects or test fakes).
*)
type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
  walk_tile : Grid_geometry.Direction.t -> unit;
  wait_warp : unit -> unit;
}

val steps_of_args :
  Json_field.obj -> (step list, Pokemon_engine.Failure.cause) result
(** Decodes [{"steps": [{"direction": ..., "tiles": ..., "warp": ...}]}]. *)

val walk :
  log:(string -> unit) ->
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  step list ->
  unit
(** Walks each step in order: turns if needed, walks [tiles] one-tile taps, and
    waits out the fade when [warp] is true. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs ["scripted_walk"] on the live effects. *)

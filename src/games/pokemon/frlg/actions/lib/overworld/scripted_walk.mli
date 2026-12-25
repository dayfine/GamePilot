(** The ["scripted_walk"] game action: a sequence of counted walk steps in a
    room not modelled in PokemonSimulation (e.g. Fuchsia City's Fishing Guru
    house). GamePilot's own; no C++ counterpart. *)

type step = {
  direction : Grid_geometry.Direction.t;
  tiles : int;
  warp : bool;
  warp_settle_ms : int;
      (** How long the fade wait lasts after a [warp] step: 1500 ms unless the
          plan says otherwise. The Four Island Day Care's door needs 2500 ms: a
          walk sent sooner loses its first tile. *)
}
(** One directional leg of counted single-tile walk taps, optionally followed by
    a room-transition fade wait. *)

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
  walk_tile : Grid_geometry.Direction.t -> unit;
  wait_warp : int -> unit;
}
(** Primitives {!walk} uses to drive the overworld (real effects or test fakes).
*)

val steps_field :
  where:string -> string -> Json_field.obj -> (step list, string) result
(** The steps in the array field of that name, [[]] when it is left out. *)

val steps_of_args :
  Json_field.obj -> (step list, Pokemon_engine.Failure.cause) result
(** Decodes
    [{"steps": [{"direction": ..., "tiles": ..., "warp": ..., "warp_settle_ms":
     ...}]}]; [warp_settle_ms] is optional (1500). *)

val walk :
  log:(string -> unit) ->
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  step list ->
  unit
(** Walks each step in order: turns if needed, walks [tiles] one-tile taps, and
    waits out the fade when [warp] is true. *)

val walk_steps : Checkpoint_state.t -> step list -> unit
(** {!walk} on the live effects, from the way the reckoned pose faces. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs ["scripted_walk"] on the live effects. *)

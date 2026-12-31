(** Walks a leg that crosses an unbeaten trainer's sight: held whole on water
    ({!Held_crossing}) or walked in pieces with deferred tile counting on land
    ({!Trainer_crossing}). *)

open Grid_maps
open Grid_geometry

type leg = Connected_maps.place Grid_planning.Leg.t
(** One planned leg on the connected maps. *)

type at = { place : Connected_maps.place; facing : Direction.t option }
(** Where the player stands and faces. *)

type deferred_count =
  Walked_tiles.held
  * (late_battle:bool ->
    Walked_tiles.held ->
    (Walked_tiles.held option, Pokemon_engine.Failure.cause) result)
(** A land crossing piece's hold and counter, held back until the trainer's
    sight has been watched. *)

(** How crossing a leg ended. *)
type walked =
  | Plain  (** The leg does not cross an unbeaten trainer's sight. *)
  | Walked of at  (** The leg ended on its target tile. *)
  | Stopped_by_trainer of Frlg_steps.world * at * Trainer_sight.trainer list
      (** A trainer fought and stopped the walk at this place, with the updated
          world and beaten trainers. *)

val walk :
  Held_crossing_steps.config ->
  beaten:Trainer_sight.trainer list ->
  walk_plain:
    (flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
    ?count_later:deferred_count option ref ->
    at ->
    leg ->
    at) ->
  on_held_walked:(leg -> (unit, Pokemon_engine.Failure.cause) result) ->
  at ->
  leg ->
  (walked, Pokemon_engine.Failure.cause) result
(** Walks [leg] from [at] when an unbeaten trainer watches it; [Ok Plain] when
    the leg does not cross a trainer's sight and should be walked as a plain
    leg. *)

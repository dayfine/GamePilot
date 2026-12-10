(** Walks planned legs on FireRed through the shared walker
    ({!Grid_walker.Leg_walker}), warps waited out ({!Warp_wait}). Ported from
    the fork's Overworld/PokemonFRLG_OverworldWalk. Dead reckoned: each leg ends
    on its planned tile, a sign's or trainer's stop it replans from, or the tile
    a trainer's battle places the player on ([walked]). With [watch_trainers], a
    leg in an unbeaten trainer's sight is walked by {!Trainer_crossing} on land
    or {!Held_crossing} on water. *)

open Grid_maps
open Grid_geometry

type t = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Runs from a wild battle, back to the overworld. *)
  fight_trainer : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Plays the battle of a trainer who saw the player, from their text to
          the overworld after it. *)
  watch_trainers : bool;
      (** Whether legs across a trainer's sight are walked by
          {!Trainer_crossing}; else they are held as any other, for a save that
          has beaten the maps' trainers. *)
  walked : Walked_trail.t;
      (** The tiles walked since the walks last knew where the player stood,
          shared by a checkpoint's walks: a trainer's battle mid-leg places the
          player on the one a trainer not yet beaten may see. *)
  flash_delay_ms : int;
      (** From the step that set a wild battle off to its flash being seen
          ({!Walk_interrupts.wild_flash_delay_ms}), which places the player
          after the battle on an open leg. *)
  log : string -> unit;
}

type at = { place : Connected_maps.place; facing : Direction.t option }
(** Where the player stands and faces, as the walk reckons it. *)

val after_leg_watch_ms : int
(** 500: a message the last step set off shows after the hold. *)

val after_wild_leg_watch_ms : int
(** 3500: a wild battle the last step set off shows after the hold; the cap of
    the watch, which ends sooner once the screen stands still
    ({!Leg_end_still}). *)

val walk :
  t ->
  at ->
  Connected_maps.place Grid_planning.Leg.t list ->
  (at, Pokemon_engine.Failure.cause) result
(** Walks the legs from [at], with {!Walk_interrupts.probes} subscribed. Fails
    as [route_unsupported], [leg_blocked], [interrupted], [no_warp_fade],
    [fade_stuck], [trainer_battle], [message_stuck], [still_surfing],
    [trainer_unplaced], [walk_blocked], or as [flee] or [fight_trainer] fails.
*)

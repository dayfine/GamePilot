(** Walks planned legs on FireRed through the shared walker
    ({!Grid_walker.Leg_walker}), with FireRed's interrupts and warp fade-ins
    ({!Warp_fade_in}) waited out. Ported from the fork's
    [walk_overworld_route()] (Overworld/PokemonFRLG_OverworldWalk).

    The walk is dead reckoned (FireRed can't show where the player stands): each
    leg ends on its planned tile, or on a sign's or a trainer's stop it replans
    from. With [watch_trainers], a leg in an unbeaten trainer's sight is walked
    by {!Trainer_crossing} on land or {!Held_crossing} on water. *)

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
  log : string -> unit;
}

type at = { place : Connected_maps.place; facing : Direction.t option }
(** Where the player stands and faces, as the walk reckons it. *)

val warp_fade_timeout_ms : int
(** 3000: after a hold onto a warp, how long its fade may take to show. *)

val fade_up_timeout_ms : int
(** 5000: how long a warp's fade may take to come back up, and then how long the
    screen may take to stand still in full light (past that the walk goes on).
*)

val door_step_out_ms : int
(** 1000: from a warp's fade coming up, how long the game takes to walk the
    player out of a doorway, ignoring presses. *)

val after_leg_watch_ms : int
(** 500: a message the last step set off shows after the hold. *)

val after_wild_leg_watch_ms : int
(** 3500: a wild battle the last step set off shows after the hold. *)

val walk :
  t ->
  at ->
  Connected_maps.place Grid_planning.Leg.t list ->
  (at, Pokemon_engine.Failure.cause) result
(** Walks the legs from [at], with {!Walk_interrupts.probes} subscribed. Fails
    with [route_unsupported] (an action leg), [leg_blocked], [interrupted],
    [no_warp_fade], [fade_stuck], [trainer_battle], [message_stuck],
    [still_surfing], [trainer_unplaced], or as [flee] or [fight_trainer] fails.
*)

(** A plan's glide event: mount, read where the camera looks, then the glide
    steered from there ({!Sv_rules.Glide.fly}), then L on landing so the camera
    looks the way the player faces. No camera turn waits at the launch for a
    wild Pokémon to reach the player. GamePilot's own; the fork has no glide. *)

val run :
  walk:(Sv_rules.Walk_args.t -> (unit, Engine_run.Failure.cause) result) ->
  walk_and_talk:
    ((Sv_walk.Walk_and_talk.game_steps ->
     (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result) ->
  name:string ->
  Sv_rules.Glide.t ->
  (unit, Engine_run.Failure.cause) result
(** [run ~walk ~walk_and_talk ~name g]: the mount and the glide go through
    [walk] (which tracks the travel), the camera read through [walk_and_talk].
*)

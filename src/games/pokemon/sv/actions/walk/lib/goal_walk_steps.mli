(** A goal walk's steps ({!Goal_walk}, {!Landmark_fix}, {!Goal_approach}) built
    from an event's reads and presses ({!Walk_and_talk_steps}): straights raced
    as the dodge's, turns as standing right-stick holds, landmarks and the
    spot's pictures read by the key-frame probe. *)

val make :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Goal_route.t ->
  Sv_nav.Goal_walk.game_steps
(** The steps of a walk to the route's goal; a dialog that cuts a straight (on
    open ground, a fall's warp back) fails it, [unexpected_dialog]. *)

val play :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Goal_route.t option ->
  (unit, Engine_run.Failure.cause) result
(** {!Goal_walk.run} on {!make}'s steps; nothing with no goal. *)

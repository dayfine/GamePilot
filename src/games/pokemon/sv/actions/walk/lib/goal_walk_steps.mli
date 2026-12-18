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
  ?dodge_pokemon:bool ->
  no_dialog:bool ->
  Sv_rules.Goal_route.t ->
  Goal_walk.game_steps
(** The steps of a walk to the route's goal; when [no_dialog] is true, a dialog
    cutting a straight fails it ([unexpected_dialog]), otherwise it stops the
    walk cleanly (e.g. a destination cutscene). *)

val play :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  ?dodge_pokemon:bool ->
  no_dialog:bool ->
  Sv_rules.Goal_route.t option ->
  (unit, Engine_run.Failure.cause) result
(** {!Goal_walk.run} on {!make}'s steps; nothing with no goal. *)

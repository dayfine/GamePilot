(** A battle that starts before its story battle event: the run goes on at that
    event. Port of the fork's jump (Pokemon_StoryEngine.cpp,
    PokemonLZA_AutoStoryActionTable.cpp and
    PokemonLZA_AutoStorySceneMachine.cpp, on its plza/lean branch): a walk or a
    scene that sees the battle HUD fails [battle_on_screen], and the run skips
    to the next [story_battle].

    Where it differs: the runner has no jump, so the stopped event and the
    skipped ones pass at once, where the fork logs the stopped one failed. *)

type t
(** One checkpoint run's jump: none yet, or to the battle's event. *)

val make : Plza_engine.Plan.checkpoint -> log:(string -> unit) -> t
(** No jump yet, over the checkpoint's events. *)

val battle_ahead : t -> Plza_engine.Plan.event -> bool
(** A [story_battle] event comes after this one. *)

val after :
  t ->
  Plza_engine.Plan.event ->
  (unit, Engine_run.Failure.cause) result ->
  (unit, Engine_run.Failure.cause) result
(** An event's outcome, as the run takes it: [battle_on_screen] with a battle
    ahead jumps there (logged) and passes; any other outcome is the event's. *)

val run :
  t ->
  Plza_engine.Plan.event ->
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** Runs the event, or, during a jump, passes it at once until the battle's
    event; that one (or any after it, should the battle's [skip_if] skip it)
    runs and ends the jump. *)

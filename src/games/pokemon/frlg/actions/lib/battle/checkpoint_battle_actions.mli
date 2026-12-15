(** The battle events and game actions: ["grind"] ({!Grind}, its walks and heals
    this game's), ["capture"] ({!Capture} on {!Capture_steps}; its catches join
    the reckoned party), mg-05's ["prepare_berry_pp"] ({!Berry_pp}) and
    ["mail_glitch_double_battle"] ({!Mail_glitch_battle}), a plan's [train]
    ({!Trainer_battles}) and a [battle] a talk or scene started
    ({!Scene_battle}). *)

val grind : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Grinds on the plan's strategy, ended after the config's [grind_cap] battles
    when set; fails as [no_grind_strategies] (repeats) without them. *)

val capture : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Catches on the plan's patch; the player left where the pacing left them. *)

val prepare_berry_pp : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Battles paced for from the start tile, and the player back on it, facing the
    plan's pace (mg-05a declares it so). *)

val double_battle : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The mail glitch's double battle. *)

val train :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  int ->
  (unit, Pokemon_engine.Failure.cause) result
(** That many trainer battles in a row, then the event's declared pose. *)

val foes_for_event :
  Checkpoint_state.t -> Pokemon_engine.Plan.event -> string list
(** Species slugs of the foes described by a battle event's [why] (or the
    starter-matched rival team when [why] names a rival encounter). *)

val story_script :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t option
(** Damage script ranked for the event's foes from [t.party_moves], or [None]
    when [party_moves] has not been read or no member has a damaging move. *)

val story_battle :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  bool ->
  (unit, Pokemon_engine.Failure.cause) result
(** A battle a talk or scene started, [may_lose] or not, then the event's
    declared pose. *)

(** The RNG game actions: ["wild_rng"] ({!Wild_rng}), ["gift_rng"]
    ({!Gift_rng}), ["static_rng"] ({!Static_rng}) and ["egg_rng"] ({!Egg_rng}),
    each decoded with the program's options and the trainer IDs file as
    fallback, its Switch calibration applied on the ["switch"] frame model,
    hard-reset between attempts by the config's mode; a catch or a shiny gift
    joins the reckoned party. The Switch calibration is the run's console's
    ({!Checkpoint_state.config}'s [console_id]): without one, the action fails
    as [no_console] before it presses a button. *)

val runs_rng : Pokemon_engine.Plan.t -> bool
(** Whether the plan runs one of these actions, so on the Switch needs to know
    its console up front. *)

val no_console : string
(** Why a Switch RNG run without a console is refused: pass [--console ID]. *)

val wild_rng :
  ?ball_held:(string -> (bool, Pokemon_engine.Failure.cause) result) ->
  Checkpoint_state.t ->
  Pokemon_engine.Game.game_action
(** The wild RNG catch. It fails as [no_ball] before its first reset when the
    bag does not hold the plan's ball ([ball_held], default
    {!Ball_in_bag.held}). *)

val gift_rng : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The gift Pokémon RNG. A Game Corner prize reads the Coin Case first and
    fails as [prize_too_few_coins] when it can't pay
    ({!Game_corner.check_prize_coins}). *)

val static_rng :
  ?ball_held:(string -> (bool, Pokemon_engine.Failure.cause) result) ->
  Checkpoint_state.t ->
  Pokemon_engine.Game.game_action
(** The static encounter RNG, catching or parked on the shiny; its ball checked
    as {!wild_rng}'s. *)

val egg_rng : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The Day Care egg RNG ({!Egg_rng}): the held step, or the pickup and hatch; a
    shiny egg joins the reckoned party. *)

val roamer_catch : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The shiny roamer a hunt saved, found again and caught ({!Roamer_catch});
    [--options fly_slot=N] flies to Pallet Town. *)

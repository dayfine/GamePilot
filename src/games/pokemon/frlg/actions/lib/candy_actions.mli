(** The Rare Candy and evolution game actions as plan handlers:
    ["use_rare_candy"] ({!Rare_candy}), ["candy_level"] ({!Candy_level}, args
    read by {!Candy_plan}), ["evolve_member"] (a party slot evolved by Rare
    Candies, {!Candy_level.run_until_evolve}, or a stone,
    {!Stone_actions.use_stone}, as the [slot], [item] and [evolutions] options
    say) and ["evolve_catch"] (its ["species"] through [--options evolve]'s
    steps the same way, {!Evolve_catch}; a catch that stood in for the species,
    {!Party_roster.stand_in}, is kept as caught). After an evolution the
    reckoned party ({!Party_roster}) takes the species read on the summary. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** Plan handlers for ["use_rare_candy"], ["candy_level"], ["evolve_member"] and
    ["evolve_catch"], logging to [log], keeping [party] reckoned, and reading
    the last two's choices from [options]. *)

val feed_for_stats :
  log:(string -> unit) ->
  slot:int ->
  species:string ->
  level:int ->
  max_level:int ->
  (int option, Pokemon_engine.Failure.cause) result
(** Rare Candies on [slot] (at [level]) up to [max_level] or as the bag allows,
    moves declined and evolutions cancelled, so its stats pin its IVs (an RNG
    miss, whose try does not save). [Some] the level reached; [None] without a
    candy. *)

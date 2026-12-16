(** The Rare Candy and evolution game actions as plan handlers:
    ["use_rare_candy"] ({!Rare_candy}), ["candy_level"] ({!Candy_level}, args
    read by {!Candy_plan}), ["evolve_member"] (a party slot evolved by Rare
    Candies, {!Candy_level.run_until_evolve}, or a stone,
    {!Stone_actions.use_stone}) and ["evolve_catch"] (its ["species"] the same
    way, {!Evolve_catch}; a {!Party_roster.stand_in} for it is kept as caught).
    After an evolution the reckoned party takes the species read on the summary.
*)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** Plan handlers for ["use_rare_candy"], ["candy_level"], ["evolve_member"] and
    ["evolve_catch"], logging to [log], keeping [party] reckoned, and reading
    the last two's choices from [options]. *)

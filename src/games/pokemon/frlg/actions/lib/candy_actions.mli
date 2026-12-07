(** The Rare Candy and evolution game actions as plan handlers:
    ["use_rare_candy"] (one candy, {!Rare_candy} on {!Rare_candy_steps}),
    ["candy_level"] ({!Candy_level}, args read by {!Candy_plan}), and
    ["evolve_member"] (a party slot evolved by Rare Candies,
    {!Candy_level.run_until_evolve}, or a stone, {!Stone_actions.use_stone}, as
    the [slot], [item] and [evolutions] options say). After an evolution the
    reckoned party ({!Party_roster}) takes the species read on the summary. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** Plan handlers for ["use_rare_candy"], ["candy_level"], and
    ["evolve_member"], logging to [log], keeping [party] reckoned, and reading
    [evolve_member]'s choices from [options]. *)

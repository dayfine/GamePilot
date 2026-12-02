(** The Rare Candy and evolution game actions as plan handlers:
    ["use_rare_candy"] (one candy, {!Rare_candy} on {!Rare_candy_steps}),
    ["candy_level"] ({!Candy_level}, args read by {!Candy_plan}), and
    ["evolve_member"] (evolves a party slot from the overworld using Rare
    Candies via {!Candy_level.run_until_evolve} or an evolution stone via
    {!Stone_actions.use_stone}, driven by [slot], [item], and [evolutions]
    program options). After an evolution the reckoned party ({!Party_roster}) is
    updated with the species read on the summary.

    ["use_rare_candy"] logs the level read after the candy ({!Member_level}),
    the moves it learned and declined and the evolution. It fails as
    [out_of_candies] or [rare_candy_failed], or as a menu step's cause. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** Plan handlers for ["use_rare_candy"], ["candy_level"], and
    ["evolve_member"], logging to [log], keeping [party] reckoned, and reading
    [evolve_member]'s choices from [options]. *)

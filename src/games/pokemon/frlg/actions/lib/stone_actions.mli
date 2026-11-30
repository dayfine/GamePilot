(** The evolution stone game action as a plan handler: ["use_evolution_stone"]
    ({!Evolution_stone} on {!Evolution_stone_steps}), its args read by
    {!Evolution_stone.decode}. The member is found by its species or slot in the
    reckoned party ({!Party_roster}); after the evolution its summary is read
    and the party updated with the species read there. With ["expect_species"],
    another species read fails it as [species_wrong]. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** ["use_evolution_stone"]'s handler, logging to [log] and keeping [party]
    reckoned. *)

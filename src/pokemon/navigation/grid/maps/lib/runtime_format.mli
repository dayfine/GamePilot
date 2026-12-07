(** The runtime map wire formats PokemonSimulation publishes, decoded to one.

    A map file is [pokesim-runtime-map/1] (also when it has no ["format"]:
    objects in one ["objects"] list with a ["kind"], positions as ["x"] and
    ["y"]) or [pokesim-runtime-map/2] (objects in typed lists ["npcs"],
    ["items"], ["signs"], ["interactables"], positions as ["coord": [x, y]],
    wander boxes as ["min"] and ["max"], a pacing person's loop as ["path"]:
    legs of [[direction, tiles]] from their tile). {!to_v1} turns either into
    the v1 form {!Map_data} reads, as PokemonSimulation's [legacy_map] does. *)

val to_v1 : where:string -> Yojson.Safe.t -> (Yojson.Safe.t, string) result
(** The map in v1 form, without ["format"]; unknown fields are kept. Objects
    come in the order npcs, items, signs, interactables (kind ["item"]). An
    error names [where] (the file, as ["Test.json: "]) and the bad field. *)

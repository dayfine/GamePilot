(** Reads a FireRed checkpoint plan file: the JSON, its fragment calls expanded
    ({!Engine_expand.Fragment_calls}, with the fragments of
    src/games/pokemon/frlg/fragments/fragments.json and the places table's
    towns: {!Frlg_places.Place_table.resolve}), then its place routes expanded
    ({!Checkpoints_expand.Place_routes}, with FireRed's places and lifts:
    {!Frlg_places.Place_table.routes}), decoded by
    {!Pokemon_engine.Plan_decode}. A plan whose last event saves the game is
    refused: the series runner saves after each pass, so it would save twice. *)

val decode :
  source:string -> Yojson.Safe.t -> (Pokemon_engine.Plan.t, string) result
(** The plan in the JSON, its fragment calls and place routes expanded; [source]
    names it in errors. *)

val load : string -> (Pokemon_engine.Plan.t, string) result
(** The plan in the file at the path, named by its base name in errors. *)

val apply_postcondition_options :
  Run_options.t ->
  Pokemon_engine.Postconditions.t ->
  Pokemon_engine.Postconditions.t
(** Replaces the default sweeper (["blastoise"]) in party postconditions when
    [--options sweeper=SPECIES] overrides it. *)

val apply_options :
  Run_options.t -> Pokemon_engine.Plan.t -> Pokemon_engine.Plan.t
(** The plan's promises for these options: {!apply_postcondition_options}, and
    coins [gained] past a [redeem_prize_mon] raised by what the prize costs less
    in the [game] option's game than on FireRed, whose prices plans promise. *)

(** Reads a FireRed checkpoint plan file: the JSON, its fragment calls expanded
    ({!Engine_expand.Fragment_calls}, with the fragments of
    src/games/pokemon/frlg/fragments/fragments.json and the places table's
    towns: {!Frlg_places.Place_table.resolve}), then its place routes expanded
    ({!Checkpoints_expand.Place_routes}, with FireRed's places and lifts:
    {!Frlg_places.Place_table.routes}), decoded by
    {!Pokemon_engine.Plan_decode}. Every FireRed plan is loaded through it.

    A plan whose last event saves the game is refused: the series runner saves
    in the game after each pass (save-after-pass: [Console_runs.after_run] on
    the Switch, [Console_runs.after_emulator_run] on mGBA), so a save of its own
    there saves twice. A save mid-plan, before an RNG reset or a catch, stays.
*)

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

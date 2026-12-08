(** A checkpoint's start check and end place, matching the plan's
    [execution.start_signature] against the screen. Ported from
    PokemonLZA_AutoStoryGame.cpp, PokemonLZA_AutoStory.cpp,
    PokemonLZA_AutoStoryScreenEvents.cpp, and PokemonLZA_AutoStoryStarts.cpp.

    Differs from the fork: adds [near_rocks] (map pin on Taunie's rocks), checks
    an explicit end place rather than only noting autosave, and reads the party
    count across two frames ({!Plza_readers.Party_slots}). *)

val check :
  Plza_story.Steps.game_steps ->
  checkpoint_id:string ->
  at_end:Plza_rules.Screen_signature.t option ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** [check steps ~checkpoint_id ~at_end execution] verifies the screen matches
    the plan's [start_signature] or [at_end] (passes unchecked if omitted). *)

val decode :
  checkpoint_id:string ->
  Plza_engine.Plan.t ->
  (unit, Engine_run.Failure.cause) result
(** The plan's start signature decodes (no field but the five, a recorded
    minimap, not empty) and its postconditions' [place] names a recorded
    minimap: checked when the plan loads. *)

val promised_end :
  next:Plza_engine.Plan.t option ->
  Plza_engine.Plan.t ->
  (Plza_rules.Postconditions.t, Engine_run.Failure.cause) result
(** Where the checkpoint ends: its postconditions' [place], or else the next
    checkpoint's start signature (none if neither names one), paired with its
    postconditions' [flags]. *)

val read_place :
  Plza_story.Steps.game_steps ->
  checkpoint_id:string ->
  Plza_rules.Screen_signature.t ->
  Plza_rules.Screen_signature.t
(** Reads the screen fields named by an end place (opening the map if the place
    names a pin field) and logs the reading. *)

val read_end :
  Plza_story.Steps.game_steps ->
  checkpoint_id:string ->
  Plza_rules.Postconditions.t ->
  Plza_rules.Postconditions.reads
(** The runner's reads of a checkpoint's end ({!promised_end}): its place
    ({!read_place}; nothing read when it names none), then its story flags
    ({!Story_flag_read}, which opens the main menu). *)

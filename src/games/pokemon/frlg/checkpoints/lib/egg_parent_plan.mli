(** [frlg.egg_rng]'s plans, written for Blastoise's Squirtle (candied to
    Wartortle) with a Ditto that travels in the party, rewritten for the run's
    options before they are decoded: [parent] (the Pokémon left with the Ditto;
    its egg {!Frlg_actions.Egg_targets.of_parent}), [species] (the egg, its
    row's parent unless [parent] names another), [deposit_as] (the stage the
    shiny is candied to and stored as; default the egg itself, or Wartortle with
    neither [parent] nor [species]) and [ditto] ([party], [daycare] or [back]).

    An event marks what it stands for with ["egg_role"] in its args, removed
    here from every plan:
    - ["parent"]: its ["species"] (a slug or a list) has ["blastoise"] renamed
      to the parent and ["ditto"] dropped unless [ditto=party]; a ["from"] gets
      each species' living-dex slot; a [daycare_take] takes row 2 when the Ditto
      was at the Day Care first (pret ShiftDaycareSlots keeps it in her first
      row). An event left with no species is dropped.
    - ["ditto_back"]: dropped with [ditto=daycare].
    - ["hatch"]: a [candy_level] of the egg to the stored stage's level, dropped
      when the egg itself is stored.
    - ["deposit"]: ["species"] is the stored stage.

    GamePilot's own. *)

val rewrite :
  options:Run_options.t ->
  slot_of:(string -> (Frlg_actions.Living_dex_plan.slot, string) result) ->
  Yojson.Safe.t ->
  (Yojson.Safe.t, string) result
(** The plan JSON with its egg_role events rewritten ([slot_of]: a species'
    living-dex slot); a plan with none comes back as it was. [Error] for options
    that name no egg_rng egg or a [deposit_as] that is no stage of the egg, read
    only when the plan has an egg_role event. *)

val living_dex_slot :
  Frlg_text.Species_names.t ->
  string ->
  (Frlg_actions.Living_dex_plan.slot, string) result
(** {!Frlg_actions.Living_dex_plan.living_dex_slot}, [Error] for a species with
    no slot: {!rewrite}'s [slot_of] for a run. *)

(** [frlg.egg_rng]'s plans, written for Blastoise's Squirtle with a Ditto in the
    party, rewritten for the run's options before decoding: [parent] (left with
    the Ditto), [species] (the egg), [deposit_as] (the stage stored; default the
    egg, or Wartortle with neither), [ditto] ([party], [daycare] or [back]) and
    [parent_slot] (BOX/POS the parent is taken from and put back in; default its
    living-dex slot). Each event's ["egg_role"] says how it changes (see the
    .ml). GamePilot's own. *)

val rewrite :
  options:Run_options.t ->
  slot_of:(string -> (Frlg_actions.Living_dex_plan.slot, string) result) ->
  Yojson.Safe.t ->
  (Yojson.Safe.t, string) result
(** The plan JSON with its egg_role events rewritten ([slot_of]: a species'
    living-dex slot); a plan with none comes back as it was. [Error] for options
    that name no egg_rng egg, a [deposit_as] that is no stage of the egg or a
    [parent_slot] that is no box slot, read only with an egg_role event. *)

val living_dex_slot :
  Frlg_text.Species_names.t ->
  string ->
  (Frlg_actions.Living_dex_plan.slot, string) result
(** {!Frlg_actions.Living_dex_plan.living_dex_slot}, [Error] for a species with
    no slot: {!rewrite}'s [slot_of] for a run. *)

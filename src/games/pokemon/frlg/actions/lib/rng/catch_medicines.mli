(** A wild or static RNG plan's ["medicines"]: the HP medicines a Phase 1 catch
    uses from the battle's Bag on the member on the field at half HP or below,
    by slug in the order tried ({!Battle_catch_steps}, {!Battle_medicine}); its
    ["status_cures"], used on that member while its HP box shows a status
    ({!Pokemon_catch.Status_cure}); and its ["revives"], used on a fainted wall
    or chipper ({!Pokemon_catch.Catch_state.policy}'s [revives]). GamePilot's
    own: the fork's FRLG catch uses no medicine. *)

val default : string list
(** [["full-restore"; "max-potion"]]: the fork's high-risk heals at half HP or
    less (PokemonFRLG_AutoStoryBattlePolicy.cpp), its Hyper Potion left out. *)

val of_args : where:string -> Json_field.obj -> (string list, string) result
(** The plan's ["medicines"], {!default} when left out; [[]] uses none. An error
    for an entry that is not a string or not an Items-pocket item name (checked
    when the item names' file is found). *)

val default_revives : string list
(** [["max-revive"; "revive"]]: a Max Revive first, when both are held. *)

val revives_of_args :
  where:string -> Json_field.obj -> (string list, string) result
(** The plan's ["revives"], {!default_revives} when left out; [[]] uses none.
    Checked as {!of_args}. *)

val default_status_cures : string list
(** [["parlyz-heal"; "awakening"; "full-heal"; "full-restore"]]: the one-status
    cures before the cure-alls; the first held that cures the status read is
    used. *)

val status_cures_of_args :
  where:string -> Json_field.obj -> (string list, string) result
(** The plan's ["status_cures"], {!default_status_cures} when left out; [[]]
    uses none. Checked as {!of_args}. *)

val bag_of_args :
  where:string -> Json_field.obj -> (Catch_policies.bag, string) result
(** {!of_args}, {!status_cures_of_args} and {!revives_of_args} together. *)

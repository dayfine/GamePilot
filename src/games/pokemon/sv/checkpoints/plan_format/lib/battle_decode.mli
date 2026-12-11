(** A plan's battle events' args: [trainer_battle] (heal rules, a double's
    partner's moves and heals, Terastallizing) and [titan_battle] (phases, how
    the battle ends, abilities it unlocks). A malformed or unknown field is an
    [Error], as {!Json_field}'s readers return. *)

val trainer_battle :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

val titan_battle :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** As {!trainer_battle}, for a Titan's battle. *)

(** A walk event's args, read from a plan, as PLZA's walks are
    ([Plza_plan_format]'s [Walk_decode]): [legs] (required,
    [[[heading degrees, walk ms], ...]], the heading a compass bearing, whole or
    decimal), [end] (["dialog"], or left out for the legs alone) and [mode]
    (["directional"], the default, or ["directional_spam_a"]; only with an
    [end]). SV's own JSON shape. A malformed or unknown field is an [Error], as
    {!Json_field}'s readers return. *)

val walk :
  where:string -> Json_field.obj -> (Sv_rules.Walk_args.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

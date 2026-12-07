(** A walk event's args ({!Plza_rules.Walk_args}), read from a plan with the
    checks of [PokemonLZA_AutoStoryActionTable.cpp], in PLZA's own JSON shape:
    [legs] ([[[angle degrees, walk ms], ...]], required), [style], [heading],
    [wait_before_ms], [end], [earliest_end_ms] (only with an [end]) and
    [to_starter]. A fork plan needs keys renamed: [held: true] is
    [style: "steer"], [wait_ms] is [wait_before_ms], [end_after_ms] is
    [earliest_end_ms]. A malformed or unknown field is an [Error]. *)

val walk :
  where:string -> Json_field.obj -> (Plza_rules.Walk_args.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

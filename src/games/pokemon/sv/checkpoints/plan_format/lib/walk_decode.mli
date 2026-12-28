(** A walk event's args, read from a plan, as PLZA's walks are
    ([Plza_plan_format]'s [Walk_decode]), in SV's own JSON shape: how the player
    travels ([by]), one path ([legs], a [route] on a [map] or by its file's
    name, [sticks], [timed_sticks] or [segments]), and optionally how it ends
    ([end], [mode]), an L after mounting ([recenter]) and what a wild battle on
    the walk meets: the move it fights with first ([wild_move]), or a flee
    ([wild]). Each field's forms sit beside its decoder in the [.ml]. A
    malformed or unknown field is an [Error], as {!Json_field}'s readers return.
*)

val walk :
  where:string -> Json_field.obj -> (Sv_rules.Walk_args.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

(** A walk event's args, read from a plan, as PLZA's walks are
    ([Plza_plan_format]'s [Walk_decode]): [by] (["on_foot"], the default,
    ["ride"], or ["dash"] with [legs] or a [route]; ["swim"], ["high_jump"],
    ["glide"] and ["climb"], which have no movement yet, are refused; whether
    the program has unlocked [dash] by then is
    [Sv_autostory_series.Ability_gate]'s check), one path, [legs]
    ([[[heading degrees, walk ms], ...]], the heading a compass bearing, whole
    or decimal), a [route] on a [map] (with an optional [start], [[x, y]] where
    the walk begins on that map), or [sticks] (each [[direction, ms]], the
    direction ["forward"], ["back"], ["left"] or ["right"],
    [[direction, ms, "jump"]] with B held, or [[x, y, ms]] for any other tilt);
    [end] (["dialog"], ["dialog_race"], ["enter_door"], ["battle"] after a
    [route] alone, or left out for the path alone; a ride or a dash ends in no
    dialog) and [mode] (["directional"], the default, or ["directional_spam_a"];
    only with an [end]); [recenter] ([true]: L pressed once after getting into
    [by]; default [false]). SV's own JSON shape. A malformed or unknown field is
    an [Error], as {!Json_field}'s readers return. *)

val walk :
  where:string -> Json_field.obj -> (Sv_rules.Walk_args.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

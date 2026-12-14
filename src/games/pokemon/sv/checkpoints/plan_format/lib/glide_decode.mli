(** A [glide] event's args, read from a plan: [face] (a compass heading),
    [open_ms] and [total_ms], an optional [pre_ms] (default
    {!Sv_rules.Glide.default_pre_ms}) and optional [turns], a list of
    [[at_ms, heading]] the glide bends to in the air; times counted from the
    glide's start after the turn. The B presses are not written:
    {!Sv_rules.Glide} builds them. A missing, malformed or unknown field, or
    times that leave no room for the presses, is an [Error]. *)

val glide : where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

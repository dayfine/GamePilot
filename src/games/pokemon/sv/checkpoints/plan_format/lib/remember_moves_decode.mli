(** A [remember_moves] event's args, read from a plan: [member] (the party slot,
    1 to 6) and [moves], at least one, each an object with [row] (the move's row
    in the remember list at that moment, from 0; [null] or left out: the first
    row of the move's type), [type] (a {!Sv_rules.Move_type.name}) and
    [forget_slot] (the move slot it replaces, 1 to 4, when the member knows four
    moves; [null] or left out only when it has a free slot). A malformed or
    unknown field is an [Error], as {!Json_field}'s readers return. *)

val remember_moves :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

val lead_with :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** A [lead_with] event's args: [moves], 1 to 4 {!Sv_rules.Move_type.name}s, the
    types the member's moves page shows top first. Reads the summary moves the
    way [remember_moves] checks them, so it sits beside it. *)

val party_check :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** A [party_check] event's args: [slots], each [slot] (1 to 6, listed once) and
    [moves] (1 to 4 {!Sv_rules.Move_type.name}s, the moves page top first):
    [{"slots": [{"slot": 1, "moves": ["fire", "fire", "normal", "dark"]}]}]. *)

val action_of_plan :
  string ->
  (where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result) option
(** The reader of a [remember_moves], [lead_with] or [party_check] event's args;
    [None] for any other kind. *)

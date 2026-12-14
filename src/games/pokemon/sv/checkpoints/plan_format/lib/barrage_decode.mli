(** A [star_barrage] event's args, read from a plan: the script as [steps] (each
    [["hold", ms]], [["face", degrees]], [["lets_go"]] or [["wait", ms]]) or as
    [stops], one per paragraph of the fork's script ([ahead_ms], [walk], [aim],
    [lets_go_at] or [lets_go], [wait_ms]; expanded into the same steps as
    barrage_decode.ml says), [lets_go_wait_ms] (default 6000) and [end_wait_ms]
    (default 20000), the fork's waits (checkpoint 33 in
    PokemonSV_AutoStory_Segment_15.cpp). A malformed or unknown field is an
    [Error], as {!Json_field}'s readers. *)

val star_barrage :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

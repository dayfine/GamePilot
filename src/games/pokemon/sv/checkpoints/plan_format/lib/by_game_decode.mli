(** An event's [by_game] args, read from a plan: per game of the pair
    (["scarlet"], ["violet"]), an object of args laid over the event's shared
    args, a key it names replacing the shared one. An event with [by_game] is a
    {!Sv_rules.Action.By_game} of both games' actions, each read as the event's
    kind; a game [by_game] leaves out plays the shared args. *)

val by_game :
  (where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result) ->
  where:string ->
  Json_field.obj ->
  (Sv_rules.Action.t, string) result
(** [by_game read ~where args]: [read ~where args] when [args] hold no
    [by_game], else both games' actions. An unknown game, an empty or nested
    [by_game], or an error in one game's args (its message naming
    ["by_game.<game>: "]) is an [Error]. *)

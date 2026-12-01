(** Reads the Pokémon actions ({!Pokemon_rules.Pokemon_action}) from a plan,
    with the format's fallbacks filled in. *)

open Pokemon_rules

val decoder :
  game:string ->
  string ->
  (where:string -> Json_field.obj -> (Pokemon_action.t, string) result) option
(** The decoder of the kind of that name, given the event's [args] ([where]
    their prefix), or [None] when the name is not a Pokémon kind. An unknown arg
    is an error, as a malformed one is. [game] is the plan's: a [route]'s
    optional args ([fight_wild], [fight_trainers], [avoid_holes]) each name the
    games whose walk honours them, and a plan of another game that sets one is
    an error naming the arg and the game. Left out, an arg takes its default in
    every game. *)

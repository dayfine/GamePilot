(** Reads the Pokémon actions ({!Pokemon_rules.Pokemon_action}) from a plan,
    with the format's fallbacks filled in. *)

open Pokemon_rules

val decoder :
  game:string ->
  string ->
  (where:string -> Json_field.obj -> (Pokemon_action.t, string) result) option
(** The decoder of the kind of that name, given the event's [args] ([where]
    their prefix), or [None] when the name is not a Pokémon kind. An unknown or
    malformed arg is an error, and so is a [route] arg the plan's [game] does
    not honour. *)

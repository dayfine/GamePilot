(** A box Pokémon moved into the party in MOVE POKéMON: MOVE on its slot, the
    hand carried to the party panel, PLACE in the party's first free slot, the
    species checked there. Shared by {!Box_to_party}'s walk and its named slots.
    GamePilot's own: the fork has no withdraw. *)

val read_species : Move_pokemon.game_steps -> string option
(** PKMN DATA's species, read twice before giving up. *)

val check_room :
  Move_pokemon.game_steps -> int -> (unit, Pokemon_engine.Failure.cause) result
(** From the box title, whether the party has room for this many more; the hand
    back on the title. Fails as [party_full], the PC closed. *)

val grab :
  log:(string -> unit) ->
  Move_pokemon.game_steps ->
  box:int ->
  pos:int ->
  string ->
  (unit, Pokemon_engine.Failure.cause) result
(** The Pokémon on [pos] of [box] (the hand on it) into the party, checked as
    this species there; the hand ends on the box's position 0. *)

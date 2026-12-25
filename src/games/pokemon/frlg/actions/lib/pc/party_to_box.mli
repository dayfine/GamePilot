(** Stores one party member in a chosen PC box slot, in one MOVE POKéMON session
    over {!Move_pokemon}'s game steps: the slot checked empty first, the member
    found on the party panel, grabbed (MOVE), and placed (PLACE, never SHIFT).
    New: the fork stores only through DEPOSIT, into the first box with room. *)

val party_slots : int
(** 6. *)

val to_free_party_slot :
  Move_pokemon.game_steps -> int -> (int, Pokemon_engine.Failure.cause) result
(** Holding a Pokémon, the party shown, the hand on this party slot (from 1): A
    on each slot down until the menu offers PLACE; that slot. PKMN DATA shows
    the held Pokémon, not the slot, so only the menu tells an empty one. Fails
    as [party_return_failed] when no slot offers PLACE. *)

val open_at_box :
  Move_pokemon.game_steps -> int -> (unit, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC to this box's title in MOVE POKéMON, Box 1
    found by {!Move_pokemon.find_named_box1}; when it is not, the PC is closed
    and its cause returned. *)

val run :
  log:(string -> unit) ->
  Move_pokemon.game_steps ->
  Pc_deposit_steps.target ->
  Living_dex_plan.slot ->
  (int, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC back to it, with the member in the slot:
    its party slot (from 1); an egg passes on blank PKMN DATA. Fails as
    [deposit_slot_occupied], [move_slot_occupied] (the member back in the party,
    PC closed), [no_member], [party_return_failed], or {!Move_pokemon.run}'s. *)

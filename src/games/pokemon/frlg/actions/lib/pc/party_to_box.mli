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

val place_in_party :
  Move_pokemon.game_steps ->
  box:int ->
  pos:int ->
  string ->
  (string, Pokemon_engine.Failure.cause) result
(** Carries a held [species] from [pos] in [box] into the party's first free
    slot, confirms it, hides the party, and returns ["party slot N"]. *)

type last_box = int option ref
(** The box this run last left the PC on, set once a look at all 14 boxes found
    one Box 1; [None] before that. The PC opens on the box it was left on
    (pokefirered [StorageGetCurrentBox]). *)

val open_at_box :
  last_box:last_box ->
  Move_pokemon.game_steps ->
  int ->
  (unit, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC to this box's title in MOVE POKéMON, by way
    of Box 1: straight from [last_box], else (or when Box 1 is not there, after
    a reset or another PC action) found among all 14; when it is not, the PC is
    closed and its cause returned. *)

val run :
  log:(string -> unit) ->
  last_box:last_box ->
  Move_pokemon.game_steps ->
  Pc_deposit_steps.target ->
  Living_dex_plan.slot ->
  (int, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC back to it, with the member in the slot:
    its party slot (from 1); an egg passes on blank PKMN DATA. Fails as
    [deposit_slot_occupied], [move_slot_occupied] (the member back in the party,
    PC closed), [no_member], [party_return_failed], or {!Move_pokemon.run}'s. *)

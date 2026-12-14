(** Stores one party member in a chosen PC box slot, in one MOVE POKéMON session
    over {!Move_pokemon}'s game steps: the slot checked empty first, the member
    found on the party panel, grabbed (MOVE), and placed (PLACE, never SHIFT).
    New: the fork stores only through DEPOSIT, into the first box with room. *)

val party_slots : int
(** 6. *)

val run :
  log:(string -> unit) ->
  Move_pokemon.game_steps ->
  Pc_deposit_steps.target ->
  Living_dex_plan.slot ->
  (int, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC back to it, with the member in the slot:
    its party slot (from 1). Fails as [deposit_slot_occupied] (nothing held),
    [move_slot_occupied] (SHIFT: the member back as the party's last, PC
    closed), [no_member], [party_return_failed], or {!Move_pokemon.run}'s. *)

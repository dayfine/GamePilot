(** The PC withdraw on the game ({!Pc_withdraw_steps}): from the overworld
    facing a Pokémon Center's PC, each look is a frame read by
    {!Frlg_readers.Pc_screen} and {!Frlg_readers.Pc_box_screen}'s PKMN DATA
    panel, with the row labels and the panel's species read as {!Pc_deposit}
    reads them; each press is {!Pc_deposit.press}. New: the fork has no
    withdraw. *)

val withdraw_all :
  log:(string -> unit) -> Pc_withdraw_steps.pick list -> string list
(** Moves one Pokémon for each pick (a pick twice is two of it) from the box the
    PC opens on, or else the box before or after it, into the party, in one PC
    session and one walk of those boxes, and is back on the overworld; the
    species withdrawn, in the box's order. Fails as [pc_withdraw] naming the
    screen and why, also when the three boxes run out before all were found. *)

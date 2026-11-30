(** What the battle holds as [bdsp.battle_catch] starts, decoded from its run
    options: the order of the in-battle Pokémon list, the party slots already
    fainted, and the HP medicines in the Bag.

    The list is in battle order, not the save's
    ({!Bdsp_actions.Battle_party_cursor}): at a battle's start it is the save
    order with the lead on top; a catcher started after switches in the same
    battle is told the list's order ([battle_rows]), which overrides
    [lead_slot]. The medicines are Full Restores, then Max Potions, as the
    high-risk heals of the fork's PokemonFRLG_AutoStoryBattlePolicy.cpp at half
    HP or less; its third item there, a Hyper Potion, is left out. *)

type t = {
  party_rows : int list;
      (** Save slots on the in-battle list, top to bottom; the first is on the
          field. *)
  fainted : int list;  (** Save slots already fainted. *)
  medicines : Bdsp_actions.Medicine_pocket_rows.t;
      (** Where the medicines sit in the Medicine pocket and how many there are:
          the steps count them down. *)
  medicine_order : string list;
      (** The medicines by name in the order a heal takes them. *)
}
(** The battle as the catcher starts. *)

val of_run_options : Run_options.t -> lead_slot:int -> (t, string) result
(** Decodes [battle_rows], [fainted_slots], [full_restores], [full_restore_row],
    [max_potions] and [max_potion_row]; an error names the option and what it
    takes. *)

val format_summary : t -> string
(** One line: the list's rows, the fainted slots and the medicines held. *)

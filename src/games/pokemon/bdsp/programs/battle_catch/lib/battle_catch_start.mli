(** What the battle holds as [bdsp.battle_catch] starts, decoded from its run
    options: the order of the in-battle Pokémon list and the party slots already
    fainted.

    The list is in battle order, not the save's
    ({!Bdsp_actions.Battle_party_cursor}): at a battle's start it is the save
    order with the lead on top; a catcher started after switches in the same
    battle is told the list's order ([battle_rows]), which overrides
    [lead_slot]. *)

type t = {
  party_rows : int list;
      (** Save slots on the in-battle list, top to bottom; the first is on the
          field. *)
  fainted : int list;  (** Save slots already fainted. *)
}
(** The battle as the catcher starts. *)

val of_run_options : Run_options.t -> lead_slot:int -> (t, string) result
(** Decodes [battle_rows] and [fainted_slots]; an error names the option and
    what it takes. *)

val format_summary : t -> string
(** One line: the list's rows and the fainted slots. *)

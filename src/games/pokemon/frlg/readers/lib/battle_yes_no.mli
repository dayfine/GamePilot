(** Reader: the YES/NO box of a battle, over the right end of the teal text box.
    Ported from the fork's Dialogs/PokemonFRLG_BattleDialogs
    (BattleLearnDialogDetector) and PokemonFRLG_BattleScreenDetector
    (battle_yes_no_shows: the box's slate frame, so a white battle background is
    not taken for the box). It reads the box, not the question. *)

val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val min_frame_share : float
(** The box's slate blue left frame covers at least this share of a box 8 game
    pixels wide around it: 2 of those 8 pixels on nearly every row. It reads
    0.35 with the box, at most 0.025 in battles without it. *)

(** {1 Reader} *)

val yes_no_box : Effects.measurements -> bool
(** The white YES/NO box with its slate frame beside the teal text box. With
    {!Battle_screen.probes} subscribed, the text box's top reads on
    {!Battle_screen.text_box_top_id}, which the é of "POKéMON" does not break.
*)

val move_learn : Effects.measurements -> bool
(** The YES/NO box with the player's HP box's left end beside it
    ({!Battle_screen.player_box_left}): a move to learn, where "Use next
    POKéMON?" has the fainted battler's box gone. The YES/NO box covers the HP
    box's right end. *)

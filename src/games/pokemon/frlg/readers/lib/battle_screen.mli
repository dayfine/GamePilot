(** Readers: a battle on screen. Ported from the fork's
    Inference/PokemonFRLG_BattleTextBoxDetector (the text box),
    Dialogs/PokemonFRLG_BattleDialogs (the action menu and level-up stats box),
    and PokemonFRLG_BattlePokemonDetector (the two HP boxes); the boxes are
    theirs, relative to the game picture, unless a reader says otherwise.

    The battle text box is dark teal with a white line and a gold band above it.
    The menu is a white box on the right of a shorter teal box. *)

val probes : Wire.probe_spec list
(** Every probe the readers need. *)

val start_probes : Wire.probe_spec list
(** The text box's 4 of the 28: enough for {!battle_shows} to see a battle
    start, which opens with the text box ("Wild X appeared!", a trainer's
    challenge). *)

val text_box_top_id : string
(** The text box's top edge probe (["battle.box.top"], in {!probes}): a strip
    just under the box's top border, above the first line's tallest letters. *)

val teal_box : Effects.measurements -> string -> bool
(** The probe with this id ({!Solid_color.probe}) shows the text box's flat
    teal, as the fork tests it. *)

(** {1 Readers} *)

val battle_text_box : Effects.measurements -> bool
(** The full-width teal text box, with its white line and gold band: a battle's
    opening and its messages. *)

val battle_menu : Effects.measurements -> bool
(** The action menu beside a short teal box (any language; Japanese has its own
    boxes). The Safari Zone's BALL / BAIT / ROCK / RUN menu is the same box. *)

val player_box : Effects.measurements -> bool
(** The player's HP box (bottom right): gone once the player's battler fainted.
*)

val player_box_left : Effects.measurements -> bool
(** The left end of the player's HP box: its left and bottom edges and its
    background, which a battle's YES/NO box, over the box's right end, leaves
    showing ({!player_box} needs the right edge too). *)

val foe_box : Effects.measurements -> bool
(** The foe's HP box (top left). *)

val ally_boxes : Effects.measurements -> bool
(** Either of a double battle's two HP boxes on the player's side (right of the
    middle, one above the other), which sit where {!player_box} does not look.
    Not in the fork, whose Mail Glitch battle loop has no evolution hold to tell
    them from. Measured on mGBA only. *)

val foe_left_box : Effects.measurements -> bool
(** The left foe's HP box in a double battle, the upper of the two at the top
    left; it goes away when that foe faints. Not in the fork. *)

val hp_box : Effects.measurements -> bool
(** The player's or the foe's HP box, on a battle background that is neither
    white nor the sand of a battle in a cave, or a double battle's
    {!ally_boxes}. *)

val move_menu : Effects.measurements -> bool
(** The move menu: a white moves box and a white PP box with the dark frame
    between them. Not in the fork (its move cursor reader needs waterfill);
    measured on mGBA frames, singles and doubles. *)

val level_up_box : Effects.measurements -> bool
(** The stats box after a level up (either page), which covers the text box's
    right end. *)

val battle_shows : Effects.measurements -> bool
(** Any of the readers above: what the settle rule counts as a battle. *)

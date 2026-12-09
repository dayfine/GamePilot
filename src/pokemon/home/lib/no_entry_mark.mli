(** Reader: the no-entry mark on HOME's box screen (the left pane,
    {!Box_view.Home_box}): a pink circle with a slash, drawn at the top right of
    a slot's icon when that Pokémon cannot enter the connected game.

    Each slot's mark is searched for by a [core.template_match@1] probe with
    [ink]: the masks of the mark's pink, so the score is the share of pixels
    whose mask differs from the mark's (template: 36x36, cut from the first slot
    of HOME box 300 connected to Scarlet). A red or pink Pokémon behind the
    corner fills the mask in other shapes, which a plain count of red pixels
    would take for the mark. On the test captures of boxes 296-300, each with
    its colours shifted as another capture card might show them: a marked slot
    scores 0.043 at most, any other slot (empty, or a red, pink or white
    Pokémon) 0.33 at least. *)

val probes : Effects.template_hash -> Wire.probe_spec list
(** One probe per slot of HOME's box, with the mark's template. *)

val marked : Effects.measurements -> Box_view.slot -> bool
(** The slot shows the mark: its probe scores {!max_score} or less. A slot of
    the game's box has no probe and never reads marked. *)

val max_score : float
(** 0.12. *)

val score : Effects.measurements -> Box_view.slot -> float option
(** The slot's probe score, for logs. *)

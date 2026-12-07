(** Readers: the windows the party menu opens over itself while an item is used
    on a member: a Rare Candy's level-up stats window
    ([sLevelUpStatsWindowTemplate]), and the YES/NO box of a move to learn
    ([sPartyMenuYesNoWindowTemplate]; it reads the box, not the question).
    Ported from the fork's Inference/Dialogs/PokemonFRLG_PartyDialogs.cpp
    (English only); the boxes are theirs. Not yet checked on page 1 of the stats
    window, nor on any mGBA frame of either window. *)

val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val max_border_distance : float
(** The border's channel shares lie within this of (120, 115, 140)'s: 0.25, the
    fork's. *)

val max_border_stddev_sum : float
(** ...and it is flat: 20, the fork's. *)

(** {1 Readers} *)

val level_up_box : Effects.measurements -> bool
(** The level-up stats window shows, either page. *)

val level_up_page : Effects.measurements -> int option
(** Which page: 1 (each stat's rise) or 2 (the totals); [None] without the
    window. *)

val move_learn_box : Effects.measurements -> bool
(** The party menu's YES/NO box: a move to learn, or to stop teaching. Where it
    differs: the party's teal background must show left of it too, since the
    overworld's save question is the same window in the same place. *)

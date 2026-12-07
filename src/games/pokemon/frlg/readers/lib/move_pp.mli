(** Reader: the move menu's chosen move has no PP left: its "PP current/max" is
    red (pokefirered battle_message.c, GetCurrentPpToMaxPpState). Ported from
    the fork's out-of-PP detector in
    Inference/Dialogs/PokemonFRLG_BattleDialogs.cpp; its box. Not yet checked on
    a capture of a move at 0 PP. *)

val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val min_red_share : float
(** Red covers more than this share of the PP line (the fork's 0.01). The game
    draws 0 PP in (238, 0, 0), inside the range, a quarter or half left in
    orange or yellow, outside it (graphics/interface/text_pp.pal). *)

(** {1 Reader} *)

val no_pp_left : Effects.measurements -> bool
(** The move menu shows, its PP in red. *)

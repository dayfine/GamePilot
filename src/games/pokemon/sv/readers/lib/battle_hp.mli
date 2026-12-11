(** Reader: active Pokémon's battle HP bar color on the left tip.

    Samples a single [core.color_stats@1] box over the left tip of the player's
    active battle HP bar. Green HP ([g - r >= 60] and [g >= 140]) is healthy;
    yellow, orange, red, or sliver HP is low. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.color_stats@1] probe ([sv.battle_hp_left]) over the left tip of
    the active Pokémon's battle HP bar. *)

val bar_probes : picture:Wire.box -> Wire.probe_spec list
(** Two [core.color_count@1] probes over the HP bar on the action menu's card,
    its whole length and its top three rows, above the HP digits (1080p x
    100-379, y 947-949): its green pixels ([sv.battle_hp_bar_green]) and its
    yellow, orange or red ones ([sv.battle_hp_bar_warm]). *)

val fraction : Wire.frame -> float option
(** The share of the bar lit, 0 to 1: the HP left, within about 0.01. [None]
    when the probes are absent. Only meaningful at the action menu, where the
    card shows. *)

val partner_bar_probes : picture:Wire.box -> Wire.probe_spec list
(** {!bar_probes} over a double battle's right card, the partner's: the same bar
    moved 330 px right (1080p x 430-709, y 947-949)
    ([sv.battle_hp_partner_bar_green], [sv.battle_hp_partner_bar_warm]). *)

val partner_fraction : Wire.frame -> float option
(** {!fraction} of the right card's bar: the partner's HP left, 0 to 1. Read
    from 640-wide frames within about 0.03. Only meaningful at a double's action
    menu, where both cards show. *)

val is_low : Wire.frame -> bool
(** [true] when [sv.battle_hp_left] is present and not green (yellow, orange,
    red, or sliver); [false] when green or when the probe is absent. *)

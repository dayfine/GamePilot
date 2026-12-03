(** Reader: active Pokémon's battle HP bar color on the left tip.

    Samples a single [core.color_stats@1] box over the left tip of the player's
    active battle HP bar. Green HP ([g - r >= 60] and [g >= 140]) is healthy;
    yellow, orange, red, or sliver HP is low. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.color_stats@1] probe ([sv.battle_hp_left]) over the left tip of
    the active Pokémon's battle HP bar. *)

val is_low : Wire.frame -> bool
(** [true] when [sv.battle_hp_left] is present and not green (yellow, orange,
    red, or sliver); [false] when green or when the probe is absent. *)

(** Reader: the poison badge on the lead's card at the battle's action menu.

    A poisoned lead's card shows a magenta badge under its HP bar ("中毒" in
    Traditional Chinese), shaded from about (35, 8, 45) at its top to (190, 95,
    230) at its foot; with no status the card's navy shows there. One
    [core.color_stats@1] box over the badge's right end, past its word: read
    only at the action menu, where the card stands still. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.color_stats@1] probe ([sv.battle_status_badge]) over the badge. *)

val poisoned : Effects.measurements -> bool
(** [true] when [sv.battle_status_badge]'s mean is magenta: red and blue
    together well over green, and blue well over green (a red HP bar sliding
    past is not); [false] otherwise or when the probe is absent. *)

val magenta_score : Wire.rgb -> float
(** The mean of red and blue less green: 64 to 70 on the badge, 6 at most on the
    card's navy and the field. Poisoned from 35. *)

val blue_over_green : Wire.rgb -> float
(** Blue less green: 82 to 86 on the badge, 33 at most off it. Poisoned from 55.
*)

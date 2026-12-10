(** Reader: the poison badge on the lead's card at the battle's action menu.

    A poisoned lead's card shows a magenta badge under its HP bar, its word in
    white ("中毒" in Traditional Chinese, "POISONED" in English, which fills the
    badge), shaded from about (35, 8, 45) at its top to (190, 95, 230) at its
    foot; with no status the card's navy, or what shows through it, is there.
    One [core.color_count@1] box over the whole badge counts its lit magenta
    pixels, so the word's length does not matter: read only at the action menu,
    where the card stands still. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.color_count@1] probe ([sv.battle_status_badge]) over the badge,
    counting red from 120, green to 80 and blue from 140. *)

val share : Effects.measurements -> float option
(** The badge box's share of lit magenta pixels: 0.19 to 0.22 on a settled badge
    in run frames, 0.04 at most with no badge; [None] when the probe is absent.
*)

val poisoned : Effects.measurements -> bool
(** [true] when {!share} is at least 0.12; [false] otherwise or when the probe
    is absent. *)

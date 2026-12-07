(** Reader: how many of the party bar's six slots hold a Pokémon. Ported from
    PokemonLZA_PartyBarDetector.cpp: its bar detection and per-slot HP bar
    check. The bar must show ({!Party_bar.shown}); slots fill left to right, so
    the count is one past the rightmost slot that is sent out
    ({!Party_marker.down_slot}) or shows an HP bar.

    Where it differs: the trough's limit depends on the card's brightness, and a
    probe's test is fixed when it is subscribed, so a read takes two frames: the
    cards ({!card_probes}), then the bars' tests made from them ({!bar_probes}).
*)

val card_probes : picture:Wire.box -> Wire.probe_spec list
(** The six cards' [core.color_stats@1] probes. *)

val cards : Effects.measurements -> float list option
(** The six cards' mean brightness; [None] when a probe is missing. *)

val bar_probes : picture:Wire.box -> float list -> Wire.probe_spec list
(** The bars' probes for these card brightnesses: 14 per slot. *)

type bar = { hp : float; strict : float; relaxed : float }
(** One bar's shares of its pixels: HP colours, and HP colours or darker than
    0.65 (strict) or 0.72 (relaxed) of its card. *)

val bars : Effects.measurements -> bar list option
(** The six bars, from {!bar_probes}' results. *)

val filled : sent_out:int option -> bar list -> int
(** One past the rightmost slot sent out or with an HP bar; 0 for none. *)

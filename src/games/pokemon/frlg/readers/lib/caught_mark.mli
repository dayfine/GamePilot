(** Reader: the Poké Ball mark on a wild foe's HP box, drawn when the foe's
    species is caught in the Pokédex (pret pokefirered
    [src/battle_interface.c]). New: the fork reads no such mark. A capture that
    collects species runs from a marked foe without opening the Pokédex. The
    mark hides while the foe has a status, and never shows in trainer battles,
    the first battle or the Old Man's. Headroom: the mark fills 0.26 at least,
    no mark 0.06 at most; the cream's lowest channel 200 at least. *)

val probes : Wire.probe_spec list
(** Every probe {!caught} needs. *)

val dark_max : int
(** The mark's outline, (74, 66, 90) on mGBA: each channel at most this. Its
    grey band, (132, 132, 140), is above it. *)

val min_share : float
(** A mark: outline pixels in its box at least this share... *)

val max_share : float
(** ...and at most this: a box that dark is not the cream HP box. *)

val min_cream_channel : float
(** The cream above and left of the mark ((255, 255, 222) on mGBA): each
    channel's mean at least this... *)

val max_cream_stddev_sum : float
(** ...and the channels' stddev summed at most this. *)

val caught : Effects.measurements -> bool
(** The foe's HP box, settled, with the mark. *)

val read : Effects.measurements -> bool option
(** {!caught}, or [None] on a frame without the probes (one measured before they
    were subscribed). *)

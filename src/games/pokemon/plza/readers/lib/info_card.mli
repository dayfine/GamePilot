(** Reader: Mystery Gift's info card, the white card with a dark down arrow in
    its bottom right corner, by its layout alone: no text is read, so it reads
    in any language. Ours (not in the fork).

    What the card says is not read: after the Internet list's A it is taken for
    "received before", after a code's + for "code used before"; any other
    message on this card (a connection error, say) would be taken so too. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The six strips' [color_count] probes. *)

val shown : Effects.measurements -> bool
(** The info card shows, as above. *)

val describe : Effects.measurements -> string
(** The six shares, for a log line. *)

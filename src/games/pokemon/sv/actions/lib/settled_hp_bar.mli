(** The lead's HP bar on the action menu's card ({!Sv_readers.Battle_hp}), and a
    double's partner's on the right card, read once it has slid in. *)

val read : unit -> float option
(** The bar's lit share (full = 1) once a few fresh frames agree; [None] when
    they never do, or the bar is not probed. *)

val read_partner : unit -> float option
(** {!read} on a double's right card ({!Sv_readers.Battle_hp.partner_fraction});
    an empty card (the partner fainted) never settles: [None]. *)

(** The lead's HP bar on the action menu's card ({!Sv_readers.Battle_hp}), read
    once it has slid in. Moved unchanged from {!Trainer_battle}. *)

val read : unit -> float option
(** The bar's lit share (full = 1) once a few fresh frames agree; [None] when
    they never do, or the bar is not probed. *)

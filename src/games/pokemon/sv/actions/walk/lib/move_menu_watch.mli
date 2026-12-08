(** How long a wild battle's move menu has stayed up. A move with no PP left
    leaves the menu up whatever A does, so a menu up for {!limit_ms} (gaps under
    {!gap_ms} included) means the fight cannot go on. *)

type t
(** Since when the move menu has shown, and when it last showed. *)

val gap_ms : int
(** A menu gone this long has closed: the count starts again. *)

val limit_ms : int
(** Longer than a move menu's normal life (A, then the turn starts). *)

val empty : t
(** No move menu seen yet: a fight's start and each battle menu. *)

val observe : t -> now:float -> on_moves:bool -> t
(** One more look at the screen at [now] (ms), the move menu up or not. *)

val stuck : t -> now:float -> on_moves:bool -> bool
(** The move menu is up at [now] and has been for {!limit_ms}. *)

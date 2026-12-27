(** Logged misses of two Unown hunts, for the in-game offset's tests: each miss
    is the in-game offsets it implies, oldest first. *)

val dilford_start : int
(** The offset the Dilford Chamber hunt started with. *)

val dilford_saved : int list list
(** The misses an earlier hunt there left in the console's history. *)

val dilford : int list list
(** The Dilford Chamber hunt's own misses. *)

val viapois_start : int
(** The offset the Viapois Chamber hunt started with. *)

val viapois : int list list
(** The Viapois Chamber hunt's misses; its history was empty. *)

val every_other : int * int -> int list
(** The offsets from the first to the last, two apart: an Unown letter's run. *)

(** Sword and Shield, Turffield's Gym mission: when a pen is done. The stack of
    hay bales beyond a pen's mat falls when its last Wooloo lands
    ({!Swsh_readers.Hay_bales}). Once the herd has seen the bales, the pen is
    done when they are missing from two looks in a row with the mat beside or
    ahead of the player (near enough that standing bales would show), or from 24
    looks taken facing north since they last showed. A herd that never saw the
    bales cannot end this way. New code, no fork counterpart. *)

type t = {
  seen : bool;  (** The bales have shown. *)
  gone_looks : int;  (** Looks in a row with the mat near and no bales. *)
  unseen_north : int;  (** Looks facing north since the bales last showed. *)
  facing_north : bool;  (** The last hold moved the player north. *)
}
(** What the herd has seen of the bales. *)

val start : t
(** Nothing seen yet. *)

val moved : t -> heading_deg:float -> moved_ms:float -> t
(** After a hold toward a heading that moved for [moved_ms]: the player faces
    north when it went north and moved at least 100 ms. *)

val note : t -> bales:bool -> mat_near:bool -> t
(** After a look on the field: whether the bales showed, and whether the mat was
    beside or ahead of the player. *)

val ended : t -> string option
(** Why the pen is done, for the log, if it is. *)

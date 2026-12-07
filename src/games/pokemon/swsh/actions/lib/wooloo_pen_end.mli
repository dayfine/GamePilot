(** Sword and Shield, Turffield's Gym mission: when a pen is done. The stack of
    hay bales beyond a pen's mat falls when its last Wooloo lands, in a cutscene
    that shows them close up ({!Swsh_readers.Hay_bales}). A look at that
    cutscene ends the pen at once. Otherwise, once the herd has seen the bales
    below the top strip, the pen is done when they are missing from two looks in
    a row with the mat beside or ahead of the player (near enough that standing
    bales would show); and once it has seen them anywhere, the top strip
    included, when they are missing everywhere from 24 looks taken facing north
    since they last showed. While the count board says Wooloo are left, only the
    cutscene ends the pen: missing bales do not. New code, no fork counterpart.
*)

type sight = {
  bales : bool;  (** The bales below the top strip. *)
  bales_far : bool;  (** The bales in the top strip. *)
  falling : bool;  (** The cutscene of their fall. *)
  mat_near : bool;
      (** A mat beside or ahead of the player, near enough that standing bales
          beyond it would show. *)
}
(** What one look saw of the bales and the mat. *)

val nothing : sight
(** No bales, no mat. *)

type t = {
  seen : bool;  (** The bales have shown below the top strip. *)
  seen_far : bool;  (** The bales have shown anywhere. *)
  fell : bool;  (** A look saw them fall. *)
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

val note : t -> sight -> t
(** After a look. *)

val ended : t -> wool_left:bool -> string option
(** Why the pen is done, for the log, if it is. [wool_left]: the count board
    says Wooloo are left, so only the cutscene ends it. *)

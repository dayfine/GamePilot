(** Sword and Shield, Turffield's Gym mission: which wool blobs moved between
    two looks, matched by nearest centre, so a log can tell a push (a blob
    rolling north as the player stands) from wandering. The camera follows the
    player, so a blob's move on screen is its own move less the player's. New
    code, no fork counterpart. *)

type move = {
  from : Wooloo_push.point;  (** Its centre on the earlier look. *)
  onto : Wooloo_push.point;  (** Its centre on the later one. *)
}
(** One blob seen on both looks. *)

val max_match_px : float
(** The farthest apart two centres can be and still be one blob: 200 px. *)

val matches :
  before:Swsh_readers.Wooloo_flock.blob list ->
  after:Swsh_readers.Wooloo_flock.blob list ->
  move list
(** Pairs each blob of [after] with a blob of [before], nearest pairs first,
    each used once, at most {!max_match_px} apart. *)

val direction : move -> string
(** ["N"], ["SE"] and the like (screen up is north), or ["still"] under 15 px.
*)

val describe :
  before:Swsh_readers.Wooloo_flock.blob list ->
  after:Swsh_readers.Wooloo_flock.blob list ->
  string
(** ["(812, 402) N 52 px, (300, 100) still; 1 new, 0 gone"]. *)

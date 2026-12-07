(** Sword and Shield, Turffield's Gym mission: a herd that keeps to one half of
    a pen ([side] of {!Swsh_rules.herd}). Wool beyond the sweep's lanes is
    pushed sideways toward the side ({!Wooloo_push.move_aside}), then north as
    usual. Until the sweep has reached its wall, the herd only walks there. New
    code, no fork counterpart. *)

val outside :
  Wooloo_sweep.t ->
  player:Wooloo_push.point ->
  Swsh_readers.Wooloo_flock.blob ->
  bool
(** Whether a blob is beyond the sweep's lanes, away from its side. *)

val targets :
  Wooloo_sweep.t ->
  Swsh_readers.Wooloo_flock.blob list ->
  Swsh_readers.Wooloo_flock.blob list
(** The targets the herd may chase now: none while a sweep with a side has not
    yet reached its wall. *)

val move :
  Wooloo_sweep.t ->
  player:Wooloo_push.point ->
  Swsh_readers.Wooloo_flock.blob ->
  Wooloo_push.move
(** The next move for a target: sideways toward the side if it is {!outside},
    otherwise north. *)

val in_lane_ahead :
  Wooloo_sweep.t ->
  player:Wooloo_push.point ->
  Swsh_readers.Wooloo_flock.blob ->
  bool
(** Whether a blob is close ahead in the player's lane, within the side's lanes,
    on the way to the far wall: the walk itself pushes it. *)

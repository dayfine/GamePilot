(** Where a walk's sticks take the player on open ground: the same pace however
    far the left stick is pushed, and a camera that turns with the right stick
    alone, at {!Sv_rules.Camera_turn}'s rate. Tilt, jumps and dashes are left
    out. Which figures are measured and which assumed is said beside them.
    GamePilot's own. *)

val after :
  before:float * float ->
  Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  Goal_walk.pose
(** The place at the moves' end, from the place at their start. [before] is the
    left stick up to then: its walk still goes on for a moment. *)

val along :
  before:float * float ->
  every_ms:int ->
  for_ms:int ->
  Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  Goal_walk.pose list
(** The places on the way, this one first, then one each [every_ms], up to
    [for_ms] or the moves' end. All three times are taken to the nearest 5 ms,
    [every_ms] as 5 at least. *)

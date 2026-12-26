(** The sticks that lead a walk on in its direction while no picture says where
    the player is: straight, the camera left as it is, so that the dodge sees
    what comes. From [on_along] in [dev/sv/keep_moving.py]. *)

val moves :
  camera:float ->
  course:float ->
  free:(Sv_rules.Walk_args.stick_move list -> bool) ->
  Sv_rules.Walk_args.stick_move list option
(** At the heading [course], or a little aside of it, the longest run that is
    [free] and near enough to where the camera, at the heading [camera], looks;
    a short one where it shows none. [None] when there is no such run. *)

val ahead : unit -> Sv_rules.Walk_args.stick_move list
(** Straight on where the camera looks. *)

val far_on :
  before:float * float ->
  Sv_nav.Goal_walk.pose ->
  float ->
  Sv_rules.Walk_args.stick_move list
(** On at this heading for long, the camera turned to it. *)

val longest_ms : int
(** Of one such run. *)

val free :
  Sv_nav.Ground_room.ground ->
  before:float * float ->
  since_ms:float ->
  Sv_nav.Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  bool
(** Whether the moves keep off all that is known, wherever the player may be by
    now: this pose is counted from a place believed so long ago. *)

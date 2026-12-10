(** Arrival at a high-risk waypoint (a plan waypoint's ["confirm": true], such
    as the foot of a ramp under a cliff): the walk never arrives there on an
    estimate nor on one minimap read. It rides in short holds ({!hold_ms}), and
    on arriving takes one map check ({!Map_check}) and goes on from its read,
    even when the minimap agreed; when the map does not read, two agreeing
    minimap reads ({!Walk_reads.agreed_read}) stand instead. After {!tries}
    rounds with neither, the walk fails [waypoint_unconfirmed].

    Ours: the fork's WorldNavigation never reads the player's position. *)

val hold_ms : int
(** The longest hold (2000 ms) into a confirm waypoint: about 27 px on a ride,
    so the ride stops short and reads rather than run on into a wall. *)

val search_px : float
(** How far from the waypoint (60 map px) the map check searches. *)

val tries : int
(** Rounds of a map check, then two agreeing reads, before the walk fails (3).
*)

val check :
  Walk_reads.game_steps ->
  Stick_walk.Move_physics.t ->
  name:string ->
  Stick_walk.Map_leg.waypoint ->
  (Arrival_check.verdict, Engine_run.Failure.cause) result
(** [check steps physics ~name w]: [Confirmed] at a read that stands inside the
    waypoint's {!Arrival_check.radius}, [Elsewhere] at one outside it (the walk
    corrects from there), or [waypoint_unconfirmed] naming the walk [name] and
    [w] after {!tries} rounds; never [Unconfirmed]. *)

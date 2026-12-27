(** What a walk knows on its plane, and of what time: the player against the
    line, the wild Pokémon seen and the ground not to run on. It is brought on
    by the walk's estimate. GamePilot's own. *)

type t = private {
  gap : Sv_avoid.Line_place.t;  (** the player against the line *)
  ground : Sv_avoid.Rock_room.points;
      (** not to run on, as known before the walk *)
  plan : Sv_avoid.Planned_dodge.t;
      (** the Pokémon, and the dodge around them *)
  at_ms : float;  (** the time the player and the Pokémon are of *)
}
(** The walk's plane at one time. *)

val start :
  Sv_motion.Loop_delays.t ->
  Sv_avoid.Line_place.t ->
  ground:Sv_avoid.Rock_room.points ->
  at_ms:float ->
  t
(** A player there, with no Pokémon known ({!Sv_avoid.Planned_dodge.start}). *)

val moved_on :
  Sv_place.Walk_estimate.t ->
  t ->
  to_ms:float ->
  stick:float * float ->
  deg:float ->
  t
(** Brought on to [to_ms], or left at its time when that is later, the unturned
    [stick] now turned by [deg]. Where the estimate has since corrected the
    player at [at_ms], the Pokémon, placed from the player, move by the same
    error. The line and the known ground stay. *)

val with_gap : t -> Sv_avoid.Line_place.t -> t
(** The same time: the line was laid anew. *)

val with_plan : t -> Sv_avoid.Planned_dodge.t -> t
(** The same time: a picture was read, or the walk stands. *)

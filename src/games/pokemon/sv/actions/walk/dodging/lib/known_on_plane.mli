(** What a walk knows on its plane, and of what time: the player against the
    line, the wild Pokémon seen and the ground not to run on. It is brought on
    by the walk's estimate. A player set down elsewhere, as after a battle,
    needs a new {!start}: a jump is taken for a correction. So is the run up to
    a place the estimate believes of a time later than [at_ms]: bring this on to
    that time before the place is looked at. GamePilot's own. *)

type t = private {
  walk : Sv_avoid.Line_place.t;  (** the player against the line *)
  ground : Sv_avoid.Rock_room.points;
      (** not to run on, as known before the walk *)
  plan : Sv_avoid.Planned_dodge.t;
      (** the Pokémon, and the dodge around them *)
  at_ms : float;  (** the time the player and the Pokémon are of *)
}
(** The walk's plane at one time. *)

val start :
  ?companions:bool ->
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
    [stick] now turned by [deg]. The Pokémon shift by any correction made of the
    player at [at_ms], then move on and are forgotten as in
    {!Sv_avoid.Pokemon_tracks.moved}. The line and the known ground stay. *)

val with_walk : t -> Sv_avoid.Line_place.t -> t
(** The same player at the same time, against a line laid anew. *)

val with_plan : t -> Sv_avoid.Planned_dodge.t -> t
(** The Pokémon and the dodge as they are at the same time. *)

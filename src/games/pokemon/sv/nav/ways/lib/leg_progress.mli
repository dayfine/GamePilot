(** Which leg of a walk told as a person would tell it
    ({!Sv_rules.Described_route}) the player is on, from what each picture shows
    and where they run; no place is needed. This module only watches. Headings
    are degrees in the route's own axes, right positive; times are the daemon's,
    in ms. GamePilot's own. *)

type look = {
  at_ms : float;
  heading : float;  (** where the player runs *)
  ground : Sv_rules.Described_route.ground option;
      (** what they run onto; [None] when it cannot be told *)
  shows : string list;
      (** the names of the walk's landmarks and sights in the picture *)
}
(** One picture, taken while the player runs. *)

type t
(** How far the walk has come. *)

val start : Sv_rules.Described_route.leg list -> t
(** On the first leg. *)

val look : t -> look -> t
(** After this picture, the next in time. A leg ends once its end has shown for
    1.5 s of running without a break; a sight ends it at once. A ground or
    heading (one nearer the end's than the leg's own) counts only after 1.5 s
    without it, the other ground that ended the leg before counted in. *)

val leg : t -> Sv_rules.Described_route.leg option
(** The leg the player is on; [None] after the last one's end. *)

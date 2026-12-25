(** How long after a leg's first hold began a trainer's text was read: a text
    too soon for the leg's own steps to have set it off says the player still
    stood where the leg starts. GamePilot's own: the fork reckons on. *)

type t
(** One leg's times. *)

val create : unit -> t
(** Before the leg's first hold. *)

val holding : t -> unit
(** A hold begins now; only the leg's first counts. Runs effects. *)

val watch : t -> Grid_walker.Leg_interrupt.t -> Grid_walker.Leg_interrupt.t
(** The interrupt, noting when a message is read; others unchanged. *)

val before_any_step : t -> bool
(** The last text was read sooner after the first hold began than a trainer's
    "!" and walk up take, so no step of the leg set it off. *)

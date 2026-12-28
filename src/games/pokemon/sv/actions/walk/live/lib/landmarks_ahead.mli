(** Which way a route's landmarks lie, from picture to picture of a run: each is
    left to the {!Landmark_reader} its [read_by] names. GamePilot's own. *)

type t
(** What a run has shown of them. *)

val start :
  (module Landmark_reader.S) list -> Sv_rules.Described_route.cue list -> t
(** Of these landmarks, those that one of the readers finds. *)

val begins : t -> t
(** A race begins: what {!probes} holds is fixed from here on. *)

val probes : t -> named:string list -> picture:Wire.box -> Wire.probe_spec list
(** To hold through the race, for the landmarks of these names. *)

val look : t -> named:string list -> camera:float -> Effects.measurements -> t
(** A picture of the race, for the landmarks of these names, taken with the
    camera in this direction. *)

val news : t -> (string * Landmark_reader.sight) list * t
(** Each landmark seen since the last [news], by name, with its newest sight. *)

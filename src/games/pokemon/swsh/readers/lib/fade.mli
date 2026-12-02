(** Full-screen black and white fade transitions in Sword and Shield. *)

(** Full-screen fade state. *)
type t =
  | None  (** No full-screen fade. *)
  | Black  (** Solid black screen (door, cutscene, or loading fade). *)
  | White  (** Solid white screen (battle or scene fade). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Top and bottom band colour-stats probes across [picture]. *)

val read : Effects.measurements -> t
(** Classifies the current frame's fade state. *)

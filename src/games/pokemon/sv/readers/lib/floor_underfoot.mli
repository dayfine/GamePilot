(** Whether the player runs over grass or over the blue stone of Area Zero's
    cave, by the colours round the feet. Blue shade in the open is told from the
    cave only by the grass in view. Read it where {!Overworld.shown} holds, and
    go by more than one picture. GamePilot's own. *)

(** What the player runs over. *)
type floor =
  | Grass  (** in sun or shade *)
  | Cave_stone  (** and next to no grass in view *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The colours round the feet, and the grass above them. *)

val lead : Effects.measurements -> float option
(** The share of grass round the feet less that of blue stone, [-1..1]; [None]
    with a probe missing. *)

val grass_in_view : Effects.measurements -> float option
(** The share of grass above the feet, [0..1]; [None] with its probe missing. *)

val on_grass : Effects.measurements -> bool option
(** Whether grass or something else fills the ground round the feet, by its
    colours. [None] over a mix, and with its probe missing. Grass in deep shade
    may read as [None] or [Some false], and so may a last strip of it under the
    feet with gravel ahead. *)

val read : Effects.measurements -> floor option
(** [None] where neither leads clearly, as over a mix, on grass in deep shade or
    in near black, over blue shade with grass in view, and with a probe missing.
    A river or a wall's shade with next to no grass in view reads as
    [Cave_stone]. *)

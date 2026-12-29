(** Whether the player runs over grass or over the blue stone of Area Zero's
    cave, by the colours round the feet. Shaded gravel in the open is as blue as
    the cave: it is told apart by the grass still in view. Read it only where
    {!Overworld.shown} holds. GamePilot's own. *)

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

val read : Effects.measurements -> floor option
(** [None] on any other floor, over a mix, on shaded gravel and with a probe
    missing: it says nothing of where the player is. *)

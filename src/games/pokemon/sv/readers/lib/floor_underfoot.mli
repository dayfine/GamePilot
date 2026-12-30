(** Whether the player runs over grass or over the blue stone of Area Zero's
    cave, by the colours round the feet. Blue shade in the open is told from the
    cave by the grass in view and the near black overhead. Read it where
    {!Overworld.shown} holds, and go by more than one picture. GamePilot's own.
*)

(** What the player runs over. *)
type floor =
  | Grass  (** in sun or shade *)
  | Cave_stone  (** with near black overhead and next to no grass in view *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The colours round the feet, the grass above them and the dark overhead. *)

val lead : Effects.measurements -> float option
(** The share of grass round the feet less that of blue stone, [-1..1]; [None]
    with a probe missing. *)

val grass_in_view : Effects.measurements -> float option
(** The share of grass above the feet, [0..1]; [None] with its probe missing. *)

val dark_overhead : Effects.measurements -> float option
(** The share of near black at the top of the picture, [0..1]; [None] with its
    probe missing. *)

val pale_and_dark : Effects.measurements -> (float * float) option
(** The shares of pale grey and of dark blue round the feet, [0..1] each: both
    are high over a boulder's face. [None] with the probe missing. *)

val on_grass : Effects.measurements -> bool option
(** Whether grass or other ground fills the picture round the feet. [None] over
    a mix, with its probe missing, and over pale and dark together: a boulder, a
    station's floor or door, a prompt's box. Grass in deep shade may read as
    [None] or [Some false]; so may its last strip with gravel or rock ahead. *)

val read : Effects.measurements -> floor option
(** [None] where neither leads clearly, as over a mix, on grass in deep shade or
    in near black, over blue shade in the open, in the cave with a lit hut's
    wall across the top of the picture, and with a probe missing. *)

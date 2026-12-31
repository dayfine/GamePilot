(** Reader: where the player stands, told by the picture, for the console's
    start check: each 16-pixel tile's mean colour, kept when the runner saves at
    a checkpoint's start and compared after that save is loaded. Ported from the
    fork's AutoStory/PokemonFRLG_AutoStoryStartFrames and StartFrameCompare.
    Where it differs: tiles are compared by their mean alone, not by quarters
    and detail, so Pokemon Tower's moving fog can read as another place. *)

val columns : int
(** 15. *)

val rows : int
(** 10. *)

val probes : Wire.probe_spec list
(** One color-stats probe per tile, row by row. *)

type t
(** Each tile's mean color, row by row. *)

val read : Effects.measurements -> t option
(** [None] when a tile's probe is missing. *)

val tiles : t -> Wire.rgb array
(** Each tile's mean color, row by row ([columns * rows] tiles). *)

val of_tiles : Wire.rgb array -> (t, string) result
(** Builds a frame from [columns * rows] tile colors, row by row. *)

type difference = { tiles : int; changed : int }
(** Tiles compared and how many moved past {!tile_change}. *)

val compare : reference:t -> t -> difference
(** Counts tiles whose per-channel mean differs by more than {!tile_change}. *)

val tile_change : float
(** 24: the fork's [TILE_CHANGE], per channel, 0..255. *)

val most_changed_percent : int
(** 25: the fork's [MOST_CHANGED_PERCENT]. *)

val same_place : difference -> bool
(** True when at most {!most_changed_percent}% of tiles changed. *)

val difference_to_string : difference -> string
(** ["12 of 150 tiles changed"]. *)

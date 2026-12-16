(** What the game's camera shows of the simulated meadow, as the readers' raw
    output: the herd probe's blobs and the "!" and "?" marks. *)

val blind : Sv_walk.Dodge_sticks.seen
(** What the walk is given before the first reading: nothing. *)

val herd_blobs :
  Meadow_world.t -> (Meadow_world.thing * Wire.Blob_find.blob) list
(** The things the herd probe returns a blob for this frame, by their kind's
    chance, with the blob each makes. *)

val marks : Meadow_world.t -> Sv_readers.Alert_mark.mark list
(** The "!" over the Pokémon that noticed the player, in view. *)

val curious_marks : Meadow_world.t -> Sv_readers.Curious_mark.mark list
(** The "?" over the curious Pokémon about to come at the player, in view. *)

val ground : Meadow_world.t -> Sv_walk.Meadow_camera.pokemon list
(** Ground not to run on (the hazards' edges) that the camera shows near the
    player, placed from the player as a ground reader would. *)

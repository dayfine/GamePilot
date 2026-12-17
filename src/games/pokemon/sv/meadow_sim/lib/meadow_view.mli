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

val ground : Meadow_world.t -> Sv_walk.Overworld_camera.pokemon list
(** Ground not to run on (the hazards' edges) that the camera shows near the
    player, placed from the player as a ground reader would. *)

val edge_sectors : Meadow_world.t -> Sv_walk.Edge_sectors.t
(** What a ground reader of the walking camera would give: in each sector the
    nearest point of a drop's or a wall's line within reach. *)

val ground_read :
  Meadow_world.t -> edges:bool -> Sv_walk.Overworld_camera.pokemon list
(** The ground the walk is shown: {!edge_sectors}' with [edges], else {!ground}
    when [MEADOW_SIM_GROUND] is set, else none. *)

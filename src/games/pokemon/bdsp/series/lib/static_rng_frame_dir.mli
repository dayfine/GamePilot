(** Where [bdsp.static_rng] saves 30 s of post-intro battle frames, when the
    environment names a folder ([GAMEPILOT_BDSP_FRAME_DIR]). *)

val load : unit -> string option
(** [GAMEPILOT_BDSP_FRAME_DIR], [None] when unset or empty. *)

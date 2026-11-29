(** Hand-cut player open-eye PNG templates, when the environment gives them, and
    the optional post-intro frame capture. Without a template the program cuts
    its own at run time ([Bdsp_static_rng.Eye_template_capture]). *)

type loaded = {
  player_eye_png : string option;
      (** Raw PNG bytes of the player's open eye facing South at the pedestal,
          from [GAMEPILOT_BDSP_PLAYER_EYE_PNG]. *)
  chamber_eye_png : string option;
      (** Raw PNG bytes of the player's open eye inside a Ramanas Park Mystery
          Space, from [GAMEPILOT_BDSP_CHAMBER_EYE_PNG]. *)
  frame_dir : string option;
      (** Optional directory from [GAMEPILOT_BDSP_FRAME_DIR] for saving
          post-intro battle frames. *)
}
(** Template bytes and capture settings resolved from the local environment. *)

val load : unit -> (loaded, string) result
(** Reads the templates [GAMEPILOT_BDSP_PLAYER_EYE_PNG] and
    [GAMEPILOT_BDSP_CHAMBER_EYE_PNG] name (each [None] when unset), and
    [GAMEPILOT_BDSP_FRAME_DIR]; [Error] for a path that does not exist. *)

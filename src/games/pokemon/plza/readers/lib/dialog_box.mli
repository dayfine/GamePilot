(** Reader: a story dialogue box shows, white, blue or teal (the screen's
    [dialog_box] reading). Ported from PokemonLZA_StoryDialogDetector.cpp over
    the three boxes of PokemonLZA_DialogDetector.cpp: the white box by its
    bottom edge (and its black advance arrow, with {!Box_and_arrow}), the blue
    one by its corner and white arrow, the teal one by its teal arrow. An arrow
    is a blob matching its template ({!Switch.Blob_template}). *)

(** What counts as a white dialogue box. *)
type white_part =
  | Box_and_arrow  (** the white box's edge and its black arrow *)
  | Box_only
      (** the white box's edge alone, which shows while its text is still typed
          (PokemonLZA_AutoStoryScreenEvents.cpp) *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probes {!shown} needs, for a game picture at [picture] in the frame. *)

val shown : white:white_part -> Effects.measurements -> bool
(** A white (as [white] asks), blue or teal box shows. [false] for a missing
    probe. *)

val blue_shown : Effects.measurements -> bool
(** The blue box alone (its corner and white arrow): the fork's blue dialogue
    detector (PokemonLZA_DialogDetector.cpp), which PLZA's title watches for as
    it enters the game (PokemonLZA_GameEntry.cpp). *)

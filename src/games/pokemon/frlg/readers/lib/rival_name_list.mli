(** Reader: the rival's name list in the new game's intro (NEW NAME, then the
    game's preset names), and which row its arrow is on. Ported from the fork's
    [rival_name_list_cursor] (AutoStory/PokemonFRLG_AutoStoryActions.cpp,
    [frlg/lean]): a white patch right of the names and below NEW NAME, and the
    Start menu's arrow box moved to each of the list's five rows. The arrow is
    read by {!Cursor_column}, as GamePilot reads every FireRed arrow, where the
    fork matches its arrow image. *)

val probes : Wire.probe_spec list
(** The white patch and the five rows' arrow boxes. *)

val rows : int
(** 5: NEW NAME and four preset names (pokefirered oak_speech.c). *)

val cursor_row : Effects.measurements -> int option
(** The arrow's row from 0 (NEW NAME) while the list shows; [None] when the
    patch is not white or no row holds the arrow clearly. A YES/NO box's right
    frame runs through the patch, so a question reads as no list. *)

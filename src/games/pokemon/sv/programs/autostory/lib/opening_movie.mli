(** Checkpoint 000 in PokemonSV_AutoStory_Segment_00.cpp, starting after
    character and name confirmation. GamePilot checks that the chair prompt
    clears after the first tilt before issuing the fork's timed left walk. There
    is no visual confirmation of the left side of the bedroom yet. *)

val run : backend:Wire.backend -> l_stick_png:string -> (unit, string) result
(** Advance the movie until the held stick prompt, stand up and walk left.
    [l_stick_png] contains the bytes of the reader's Packages asset. *)

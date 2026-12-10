(** Strength turned on at a boulder, mashed: A on it, A pressed through "Would
    you like to use STRENGTH?" (the cursor starts on YES) until its box closes,
    then, after the field effect, B through "... used STRENGTH!" until that box
    closes. Each stops on the first frame with no box, where the fork
    (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp) and the talk settle
    waited for a quiet. *)

val use : log:(string -> unit) -> Grid_geometry.Direction.t -> unit
(** From facing the boulder to the overworld with Strength on. Fails the action
    ([boulder_push]) when A shows no box or a box does not close. With no
    message after the question (Strength was already on), logs it and goes on.
*)

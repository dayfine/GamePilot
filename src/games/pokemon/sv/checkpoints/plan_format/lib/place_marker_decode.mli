(** A plan's [place_marker] ({!Sv_rules.Action.marker_spot}): [at], where the
    nearest icon's top left is moved to, [[x, y]] fractions of the frame, as the
    fork's checkpoints write it (PokemonSV_AutoStory_Segment_35.cpp); an
    optional [flypoint] (["pokecenter"], the default, or ["fast_travel"]),
    [zoom] (["keep"], the default, ["in"] or ["out"]) and [nudge], the stick's
    first move near the icon, [[x, y, ms]] (none by default). *)

val place_marker :
  where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** The event's args; [where] prefixes its errors. *)

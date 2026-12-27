(** Locations whose encounters are timed alike, so one's in-game offset is a
    good start for another. GamePilot's own. *)

val of_location : string -> string list
(** The other locations built as this one, by encounter table key: for a chamber
    of the Tanoby Ruins, the other six; [[]] for any other place. *)

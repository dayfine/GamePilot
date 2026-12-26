(** People one scene shows and who leave some time after a talk, on ground a
    walk crosses at any time: they may stand there or not. A walk goes round
    them and never holds to them as to a wall. GamePilot's own, as
    {!Scene_removed_people}. *)

val flags : string list
(** Their hide flags. *)

val listed : Grid_maps.Map_features.map_object -> bool
(** Whether the object is one of them: its hide flag is in {!flags}. *)

(** Where this machine keeps the point maps that a dodging walk's places are
    logged by ({!Sv_walk_live.Live_place_log}): the folder in
    [GAMEPILOT_SV_PLACE_MAPS]. Unset or empty, nothing is read and nothing
    logged. GamePilot's own. *)

val read : unit -> (Sv_walk_live.Point_map_files.t option, string) result
(** The folder's maps, [None] with no folder named; [Error] names the variable
    when its folder does not read. *)

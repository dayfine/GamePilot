(** Where this machine keeps the point maps that a dodging walk's places are
    read in ({!Sv_walk.Live_place_log}): the folder in
    [GAMEPILOT_SV_PLACE_MAPS]. Unset or empty, nothing is read and nothing
    logged, and a walk by a route's places is refused ({!Place_routes}).
    GamePilot's own. *)

val variable : string
(** That variable's name. *)

val read : unit -> (Sv_walk.Point_map_files.t option, string) result
(** The folder's maps, [None] with no folder named; [Error] names the variable
    when its folder does not read. *)

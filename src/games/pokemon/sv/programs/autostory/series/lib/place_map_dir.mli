(** Where this machine keeps the point maps that a dodging walk's places are
    read in ({!Sv_walk_live.Place_reader}): the folder in
    [GAMEPILOT_SV_PLACE_MAPS]. Unset or empty, nothing is read and nothing
    logged, and a walk by a route's places is refused, as it is with another set
    of maps than the route's ({!Place_routes}). GamePilot's own. *)

val variable : string
(** That variable's name. *)

val read : unit -> (Sv_walk_live.Point_map_files.t option, string) result
(** The folder's maps, [None] with no folder named; [Error] names the variable
    when its folder does not read. *)

(** Where this machine keeps the point maps that a dodging walk's places are
    read in ({!Sv_walk_live.Place_reader}): the folder in
    [GAMEPILOT_SV_PLACE_MAPS], one set of maps or a folder of such folders.
    Unset or empty, nothing is read and nothing logged, and a walk by a route's
    places is refused, as it is without the route's set ({!Named_routes}).
    GamePilot's own. *)

val variable : string
(** That variable's name. *)

val read_folder : string -> (Sv_walk_live.Point_map_files.t list, string) result
(** The set in the folder when it has a [maps.json]; else the set of each folder
    in it that has one, by name, a copy of an earlier set left out. [Error]
    names the folder that does not read, or this one when no set is found. *)

val read : unit -> (Sv_walk_live.Point_map_files.t list, string) result
(** {!read_folder} of the variable's folder, [[]] with none named; [Error] names
    the variable too. *)

val of_checkpoint :
  sets:(string * string) list ->
  Sv_walk_live.Point_map_files.t list ->
  string ->
  Sv_walk_live.Point_map_files.t option
(** The maps to read a checkpoint's places in, by its id: the set that [sets]
    ({!Named_routes.sets}) gives it. Without one its places are only logged, in
    the only set held; with several held, not at all. *)

(** SwSh's waypoint maps ([gamepilot-waypoint-map/1]), read for a plan's
    [walk_route] from [src/games/pokemon/swsh/maps/]. *)

val dir : string
(** The maps' folder, from the repo root. *)

val load : string -> (Pokemon_waypoint.Waypoint_map.t, string) result
(** The map of that area (["wedgehurst"] reads [wedgehurst.json]), found from
    the working directory like any repo file ({!Repo_io.Repo_files.require}). *)

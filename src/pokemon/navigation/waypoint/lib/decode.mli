(** Strict JSON decoder and validator for [gamepilot-waypoint-map/1] files. *)

val of_json : ?where:string -> Yojson.Safe.t -> (Waypoint_map.t, string) result
(** Decodes and validates a waypoint map from a parsed JSON value. [where]
    prefixes error messages (default: [""]). *)

val of_string : ?where:string -> string -> (Waypoint_map.t, string) result
(** Parses JSON text and decodes a waypoint map. *)

val of_file : string -> (Waypoint_map.t, string) result
(** Reads and decodes a waypoint map from a JSON file path. *)

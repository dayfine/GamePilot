(** Reading the records of a v1 map file (see {!Runtime_format}) other than its
    tiles and gates. Each reader takes the top-level object; an error names
    [where] (the file, as ["Test.json: "]) and the field. Lists and tables the
    map leaves out read as empty. *)

open Map_features

val source : where:string -> Json_field.obj -> (source, string) result
(** Required. *)

val world : where:string -> Json_field.obj -> (world option, string) result

val points :
  where:string -> Json_field.obj -> ((string * Tile_pos.t) list, string) result
(** Named tiles: ["points": {"door": [1, 2]}]. *)

val regions :
  where:string ->
  Json_field.obj ->
  ((string * Tile_pos.t list) list, string) result
(** Named non-empty lists of tiles, each in file order. *)

val flag_sets :
  where:string -> Json_field.obj -> ((string * string list) list, string) result
(** Flags set together, by name (["after_hall_of_fame"]). *)

val warps : where:string -> Json_field.obj -> (warp list, string) result
(** ["to_map"] and ["to_point"] come together or not at all; ["enter"] defaults
    to walking into the warp. *)

val objects : where:string -> Json_field.obj -> (map_object list, string) result
(** A trainer's ["looks"] defaults to the object's facing; one without either is
    an error. *)

val hidden_items :
  where:string -> Json_field.obj -> (hidden_item list, string) result
(** Each item's ["flag"] and tile; [[]] when the map has none. *)

val triggers : where:string -> Json_field.obj -> (trigger list, string) result

val connections :
  where:string -> Json_field.obj -> (connection list, string) result

val patches : where:string -> Json_field.obj -> (patch list, string) result

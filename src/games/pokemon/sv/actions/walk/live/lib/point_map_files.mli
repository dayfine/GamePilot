(** The point maps of a section's ground, read from a folder kept outside the
    repo. [maps.json] says how its pictures were taken and where each map lies:
    [{"focal": 0.656, "maps": [{"name", "source", "right", "ahead", "turn",
     "tilt"}]}]. Beside it, [NAME.points] and [NAME.descriptors] hold a map's
    bytes as [probe.upload_point_map] takes them. GamePilot's own. *)

type map = {
  place : Sv_place.Place_maps.map;  (** its name and where it lies *)
  source : string;  (** the recording it was made from *)
  points : string;  (** n x 3 little-endian float32 *)
  descriptors : string;  (** n x 128 bytes *)
}
(** One map. *)

type t = {
  id : string;  (** the set's: the same bytes in the same order, the same id *)
  focal : float;  (** focal length, as a share of the picture's width *)
  maps : map list;  (** at least one *)
}
(** A section's maps. *)

val index_file : string
(** The name of a set's index file; a folder with one holds a set. *)

val read : string -> (t, string) result
(** The folder's maps; the first thing wrong is the [Error]: a file that is
    missing or does not decode, an unknown or repeated name, a map without a
    point, or points and descriptors of different counts. *)

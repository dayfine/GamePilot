(** Validating console identifiers and FourCC codes, and reading typed fields of
    a [consoles.json] entry. *)

val default_mgba_port : int
(** Default mGBA bridge port (47810). *)

val valid_id : string -> bool
(** Whether [id] is non-empty and uses only lowercase ASCII letters, digits,
    ['-'], or ['_']. *)

val valid_capture_fourcc : string -> bool
(** Whether [s] is a 4-character printable ASCII FourCC code (not starting with
    a space, e.g. ["YUYV"], ["MJPG"]). *)

val req_string :
  where:string ->
  string ->
  (string * Yojson.Safe.t) list ->
  (string, string) result
(** Reads a required non-empty trimmed string field. *)

val opt_string :
  where:string ->
  string ->
  (string * Yojson.Safe.t) list ->
  (string option, string) result
(** Reads an optional string field ([null] or blank string is [None]). *)

val opt_port_field :
  where:string ->
  string ->
  (string * Yojson.Safe.t) list ->
  (int option, string) result
(** Reads an optional TCP port field in [1..65535]. *)

val opt_capture_fourcc :
  where:string ->
  (string * Yojson.Safe.t) list ->
  (string option, string) result
(** Reads an optional [capture_fourcc] field, validating {!valid_capture_fourcc}
    when present. *)

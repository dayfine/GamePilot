(** Reading fields out of decoded JSON. Every reader returns [Ok] the value or
    [Error] a message that names the field. In each function, the first argument
    [what] names the value being read (e.g. ["hello.result"]) for that message.
*)

type json = Yojson.Safe.t
(** A decoded JSON value, as Yojson's [Safe] parser gives it. *)

type 'a decoded = ('a, string) result
(** A value read from JSON, or the message saying what was wrong with it: the
    field (as [what.name]) and how it differs from what the reader expected. *)

val error : ('a, unit, string, 'b decoded) format4 -> 'a
(** [error fmt ...] is [Error] with the formatted message. *)

val ( let* ) : 'a decoded -> ('a -> 'b decoded) -> 'b decoded
(** [Result.bind]: the next read runs only when this one succeeded. *)

val ( let+ ) : 'a decoded -> ('a -> 'b) -> 'b decoded
(** [Result.map]: the value read, made into another. *)

val map_list : ('a -> 'b decoded) -> 'a list -> 'b list decoded
(** Reads each element in order, stopping at the first error. *)

val map_option : ('a -> 'b decoded) -> 'a option -> 'b option decoded
(** Reads the value when there is one; [None] stays [None]. *)

val fields : string -> json -> (string * json) list decoded
(** The members of an object; [what] names it in the error. *)

val field : string -> string -> json -> json decoded
(** [field what name j]: member [name] of the object [j]; missing is an error.
*)

val field_opt : string -> string -> json -> json option decoded
(** [field_opt what name j]: member [name] of the object [j], [None] when absent
    ([null] is returned as it is); an error only when [j] is not an object. *)

val to_int : string -> json -> int decoded
(** An integer; a float with no fractional part counts as one. *)

val to_float : string -> json -> float decoded
(** A number, integer or not. *)

val to_bool : string -> json -> bool decoded
(** A boolean. *)

val to_string : string -> json -> string decoded
(** A string. *)

val to_list : string -> json -> json list decoded
(** A list's elements. *)

val optional_field :
  (string -> json -> 'a decoded) ->
  string ->
  string ->
  json ->
  'a option decoded
(** [optional_field read what name j]: {!field_opt}, then [read] (naming
    [what.name]) on the member when there is one. *)

val int_field : string -> string -> json -> int decoded
(** [int_field what name j]: {!field} then {!to_int}, the error naming
    [what.name]. *)

val float_field : string -> string -> json -> float decoded
(** [float_field what name j]: {!field} then {!to_float}. *)

val string_field : string -> string -> json -> string decoded
(** [string_field what name j]: {!field} then {!to_string}. *)

val list_field : string -> string -> json -> json list decoded
(** [list_field what name j]: {!field} then {!to_list}. *)

val string_list_field : string -> string -> json -> string list decoded
(** A list of strings, e.g. [probe_kinds]. *)

val json_of_strings : string list -> json
(** A JSON list of these strings, in order. *)

val parse_json : string -> json decoded
(** Parses one JSON text; bad JSON is an error too (["bad JSON: ..."]). *)

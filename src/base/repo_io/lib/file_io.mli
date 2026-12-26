(** Library exceptions at the I/O boundary, as values: [Sys_error],
    [Unix.Unix_error] and [Yojson.Json_error] become [Error] with their message,
    so callers stay exception-free (AGENTS.md, "Errors are values"). *)

val result :
  ?json_error:(string -> string) -> (unit -> 'a) -> ('a, string) result
(** [result body] runs [body]; a library exception becomes [Error]. A JSON
    error's message goes through [json_error] (default: as it is). *)

val read : string -> (string, string) result
(** The bytes of the file at the path. *)

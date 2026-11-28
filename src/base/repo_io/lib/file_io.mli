val result :
  ?json_error:(string -> string) -> (unit -> 'a) -> ('a, string) result
(** Turns filesystem and JSON codec errors into values at the I/O boundary. *)

val lock_held : Unix.file_descr -> bool
(** Whether another process holds a write lock on the first byte. *)

(** A file or folder and everything under it, without following links: its size,
    its newest change, and removing it. Failures are [Error] values. *)

val bytes : string -> (int, string) result
(** The size of a file, or of every file under a folder. *)

val newest_mtime : string -> (float, string) result
(** The latest mtime of a folder and its own entries (not deeper). *)

val remove : string -> (unit, string) result
(** Deletes a file, or a folder and everything in it. *)

(** A file or folder and everything under it, without following links: its size,
    its newest change, and removing it. Failures are [Error] values. *)

val bytes : string -> (int, string) result
(** The size of a file, or of every file under a folder. *)

val bytes_of : string list -> int
(** The size of all of them together; one that cannot be read counts as 0. *)

val newest_mtime : string -> (float, string) result
(** The latest mtime of a folder and its own entries (not deeper). *)

val keeping_mtime :
  string -> (unit -> (unit, string) result) -> (unit, string) result
(** [keeping_mtime dir change] runs [change] and gives [dir] back the mtime it
    had before; [change]'s [Error] is returned with the mtime left as it is. *)

val remove : string -> (unit, string) result
(** Deletes a file, or a folder and everything in it. *)

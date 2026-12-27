(** A file or folder and everything under it, without following links: its size,
    its newest change, and removing it. Failures are [Error] values. *)

val bytes : string -> (int, string) result
(** The size of a file, or of every file under a folder. *)

val bytes_of : string list -> int
(** The size of all of them together; one that cannot be read counts as 0. *)

val newest_mtime : string -> (float, string) result
(** The latest mtime of a folder and its own entries (not deeper). *)

val last_write_s : string -> float option
(** {!newest_mtime}, or none when it cannot be read. *)

val is_dir : string -> bool
(** A real directory; a symlink to one is not, so a cleanup never reaches its
    target. *)

val keeping_mtime :
  string -> (unit -> (unit, string) result) -> (unit, string) result
(** [keeping_mtime dir change] runs [change] and gives [dir] back the mtime it
    had before; [change]'s [Error] is returned with the mtime left as it is. *)

val remove : string -> (unit, string) result
(** Deletes a file, or a folder and everything in it. *)

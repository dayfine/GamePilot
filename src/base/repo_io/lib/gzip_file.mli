(** A file packed with gzip: packing one, and reading one back. The machine's
    own [gzip] does the work, so a machine with none packs nothing and reads no
    packed file; failures are [Error] values. *)

val suffix : string
(** [".gz"]: a packed file is its plain name with this after it. *)

val available : unit -> bool
(** Whether this machine has a [gzip] to run. *)

val pack : string -> (unit, string) result
(** Packs the file at the path: [path ^ suffix] takes its place, with its times.
    [Error], and the file left as it was, when that name is taken or [gzip]
    fails. *)

val unpacked : string -> (string, string) result
(** The unpacked bytes of the packed file at the path. *)

val contents : string -> (string, string) result
(** A file's bytes, plain or packed: unpacked when the path ends in {!suffix},
    or when the file is gone and [path ^ suffix] is there. *)

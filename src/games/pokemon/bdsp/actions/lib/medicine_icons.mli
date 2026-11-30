(** The named medicines' icon templates for {!Bdsp_readers.Medicine_list}, each
    uploaded to the daemon the first time a heal needs it (a battle with no heal
    uploads none). *)

type t
(** The templates' PNG bytes, and the hashes of those uploaded so far. *)

val make : (string * string) list -> t
(** From each medicine's name and its PNG's bytes. *)

val template : t -> string -> (Effects.template_hash, string) result
(** The named medicine's uploaded template, uploading it the first time; an
    error (nothing is used) for a medicine with no template. *)

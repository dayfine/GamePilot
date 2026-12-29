(** Names by which the parts of a route are looked up. *)

val check : kind:string -> string list -> (unit, string) result
(** [Error] with the first name that two of them share; [kind] says what they
    are, in the plural. *)

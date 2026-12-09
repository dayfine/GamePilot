(** The template uploads a replay may answer itself: ones the recording never
    had, each allowed by name. *)

type template = { name : string; png : string }
(** A template the program may upload: a name for messages (its repo file, say)
    and its PNG bytes. *)

type t
(** The allowed templates the program has not uploaded yet. *)

val make : logged:string list -> template list -> (t, string) result
(** [make ~logged allowed]: [logged] are the PNGs the log's client uploads. An
    [Error] names an allowed template the log already uploads. *)

val take : t -> string -> (template * t) option
(** The allowed template of these bytes, not uploaded before, and the rest. *)

val hash : template -> string
(** The hash the replay answers the template's upload with. *)

val unused : t -> string list
(** The names of the allowed templates never uploaded. *)

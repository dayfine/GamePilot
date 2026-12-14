(** Flags bare [Effects.subscribe] calls outside [src/core/]. Game and engine
    code should scope subscriptions with [Effects.with_probes] so probes are
    always unsubscribed on return or exception. *)

val in_scope : string -> bool
(** [in_scope path] is true for library files under [src/] outside [src/core/].
*)

val check : Parsed_source.t -> Finding.t list
(** Reports references to [Effects.subscribe] in [src]. *)

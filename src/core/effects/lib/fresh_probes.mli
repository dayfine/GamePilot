(** Which probes a nested {!Effects.with_probes} still has to subscribe. *)

val not_held : held:string list -> Wire.probe_spec list -> Wire.probe_spec list
(** The probes whose ids no enclosing call holds, the first of each id, in their
    order. *)

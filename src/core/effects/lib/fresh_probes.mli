(** Which probes a nested {!Effects.with_probes} still has to subscribe. *)

type _ Effect.t +=
  | Held : string list Effect.t
        (** The probe ids the enclosing calls on this fiber hold: scoped by an
            effect handler, so concurrent threads in one domain do not share
            them. *)

val with_held : string list -> (unit -> 'a) -> 'a
(** Runs the function with these as the ids {!Held} answers. *)

val not_held : held:string list -> Wire.probe_spec list -> Wire.probe_spec list
(** The probes whose ids no enclosing call holds, the first of each id, in their
    order. *)

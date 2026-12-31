(** The foe of a wild hunt's battle, read among the few species its area has:
    every species' probes at once hold one frame for seconds. *)

val species : Wild_rng_plan.t -> string list option
(** The species a wild battle of the plan can be with: its slots' and the
    roamers; [None] when the slots do not read. *)

val read : Wild_rng_plan.t -> unit -> string option
(** {!Capture_steps.read_foe_species} among {!species}. *)

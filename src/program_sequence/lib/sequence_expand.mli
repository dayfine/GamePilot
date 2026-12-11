(** Expanding a {!Sequence_format.t} and CLI [--options] into concrete ordered
    steps. Handles sequence-level [selects] options ({!Run_options.Some_of}) and
    pass-through options routed to every step whose program declares them. *)

type expanded_step = {
  index : int;  (** 1-based step number across the whole sequence. *)
  iteration : int;  (** 1-based iteration number. *)
  total_iterations : int;  (** Total number of iterations after filtering. *)
  vars : (string * string) list;  (** Active [for_each] variable bindings. *)
  program : string;  (** Registered program ID. *)
  options : (string * string) list;
      (** Concrete [KEY=VALUE] options for this step (templates + pass-through).
      *)
  always : bool;  (** Copied from {!Sequence_format.step_spec.always}. *)
}
(** One concrete step to run. *)

type expanded = {
  sequence_id : string;  (** From {!Sequence_format.t.id}. *)
  title : string;  (** From {!Sequence_format.t.title}. *)
  on_failure : Sequence_format.on_failure;  (** Failure policy. *)
  steps : expanded_step list;  (** All expanded steps in execution order. *)
}
(** An expanded sequence ready for static checking and execution. *)

val own_option_decls :
  Sequence_format.t -> (Run_options.declared list, string) result
(** The sequence's own [selects] options as {!Run_options.Some_of} declarations,
    with values collected from [for_each]. *)

val declared_options :
  Sequence_format.t -> (Run_options.declared list, string) result
(** Full CLI options interface of a sequence: its own [selects] options followed
    by every pass-through option declared by its steps' programs and not already
    fixed in the sequence file. *)

val expand :
  Sequence_format.t ->
  options:(string * string) list ->
  (expanded, string) result
(** Validates [options] (own [selects] + pass-through), filters [for_each],
    substitutes [{var}] placeholders, and produces the ordered step list. *)

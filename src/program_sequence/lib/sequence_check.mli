(** Static dry-run validation of an expanded sequence before a single press:
    every step's program exists, supports the backend, passes
    {!Program_registry.check_options}, and every consecutive pair of steps
    (including across iterations) satisfies
    {!Program_registry.Console_state.fits}. *)

type checked_step = {
  step : Sequence_expand.expanded_step;  (** The expanded step. *)
  program : Program_registry.t;  (** Resolved program descriptor. *)
  checked_options : Run_options.t;  (** Validated options with defaults. *)
  states : Program_registry.Console_state.endpoints;
      (** Entry and exit console states for this step. *)
}
(** A statically verified step ready to run. *)

val check :
  ?backend:Program_registry.backend ->
  ?check_wrap:bool ->
  Sequence_expand.expanded ->
  (checked_step list, string) result
(** Validates all steps and consecutive console-state transitions. When
    [check_wrap] is [true] (default [false]), also verifies the last step's exit
    state fits the first step's entry state even for a single-iteration run. *)

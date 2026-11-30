(** A program's plan folder (Engine_series.Plan_folder) with FRLG's plans loaded
    from it. *)

include module type of struct
  include Engine_series.Plan_folder
end

val load_plan :
  plan_dir:string -> string -> (Pokemon_engine.Plan.t, string) result
(** The checkpoint's plan, loaded and checked
    (Frlg_checkpoints.Checkpoint_run.check_plan). *)

val promised_before :
  plan_dir:string ->
  string ->
  (Pokemon_engine.Postconditions.t option, string) result
(** What the checkpoint before it promised: its stated postconditions. *)

val first_start_promise :
  party:string ->
  Pokemon_engine.Postconditions.t option ->
  Pokemon_engine.Postconditions.t option
(** The promise a series' first checkpoint starts from: without its party when
    [--party] gives one ([party] not empty). The checkpoint before it ran
    elsewhere, and what it promised may no longer hold (a Paras promised,
    evolved since by another program); the roster given then decides. *)

(** A program's plan folder (Engine_series.Plan_folder) with FRLG's plans loaded
    from it. *)

include module type of struct
  include Engine_series.Plan_folder
end

val route_of_options : plan_dir:string -> Run_options.t -> string option
(** Optional route manifest name from [options] ([route=pre_e4],
    [starter=charmander], [starter=squirtle,use_mail_glitch=true] ->
    [squirtle_mail_glitch], [sweeper=...], or [species=...]: an egg RNG egg's
    parents and deposit): returns [Some name] when [routes/<name>.json] exists
    in [plan_dir], [None] for the default order. *)

val route_of_pairs : plan_dir:string -> (string * string) list -> string option
(** Same as {!route_of_options} for raw CLI [(key, value)] option pairs. *)

val load_plan :
  ?route:string ->
  plan_dir:string ->
  string ->
  (Pokemon_engine.Plan.t, string) result
(** The checkpoint's plan, loaded and checked
    (Frlg_checkpoints.Checkpoint_run.check_plan). *)

val promised_before :
  ?route:string ->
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

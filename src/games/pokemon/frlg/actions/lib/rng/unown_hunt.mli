(** [--options letter]: the letter a ["wild_rng"] hunt for Unown aims at. The
    letters a chamber gives are its encounter slots'. GamePilot's own. *)

val species : string
(** ["unown"], the species an Unown plan names and the Summary shows. *)

val declared : Run_options.declared
(** ["letter"]: [a] to [z], [!] or [?]; optional. *)

val wanted : Run_options.t -> (Frlg_rng.Unown_letter.t option, string) result
(** The letter the run asks for, if any. *)

val aimed :
  options:Run_options.t -> Wild_rng_plan.t -> (Wild_rng_plan.t, string) result
(** An Unown plan searching for the option's letter alone (its [species] becomes
    ["unown-c"]; its capture stays ["unown"]), or the error that names the
    letters its chamber has. Any other plan, or no option: the plan as is. *)

val check_plans :
  log:(string -> unit) ->
  options:Run_options.t ->
  (unit -> (Pokemon_engine.Plan.t list, string) result) ->
  (unit, string) result
(** Before a run presses anything: every Unown hunt of its plans (loaded only
    when the option is given) can give the letter ({!aimed}), and is timed by
    RNG, not [shiny=false]. Plans with no Unown hunt: logged, not refused. *)

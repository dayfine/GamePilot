(** Checkpoint series entry points for [sv.dex_rewards]: one run of its one
    checkpoint on a Switch, testing only (no reload between tries: a retry would
    need the save entered again), its passing end saved unless
    [--no-save-after-pass]. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** Read one plan file's checkpoint ID and title for the user guide. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Run the SV Pokédex rewards series on a Switch console. *)

(** Checkpoint series entry points for [pokemon_home.dex-sync-sv]. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** Read one plan file's checkpoint ID and title for the user guide. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Run the SV HOME dex sync series on a Switch console. *)

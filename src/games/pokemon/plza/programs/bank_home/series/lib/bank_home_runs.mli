(** pokemon_home.bank-plza's checkpoints on the Switch
    (Plza_checkpoint_series.Checkpoint_series), each attempt through
    {!Plza_bank_home.Bank_home_game}: Legends: Z-A's tile found on the HOME
    menu, then the events. A plan with no [start] and no [retries] is one
    attempt, so a failed bank leaves Pokémon HOME open, unsaved, for a look. The
    screen is not woken with the stick: the HOME menu and Pokémon HOME have no
    camera to nudge. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Loads the gift catalog and today's UTC date
    ({!Plza_checkpoint_series.Gift_inputs}) and runs
    {!Plza_checkpoint_series.Checkpoint_series.run_series} with bank-home's
    attempts over the catalog's moves; [program] is run.json's program fields.
*)

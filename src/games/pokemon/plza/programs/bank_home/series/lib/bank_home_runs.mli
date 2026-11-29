(** pokemon_home.bank-plza's checkpoints on the Switch
    (Plza_checkpoint_series.Checkpoint_series), each attempt through
    {!Plza_bank_home.Bank_home_game} and the engine: it first finds Legends:
    Z-A's tile on the Switch's HOME menu
    ({!Plza_bank_home.Bank_home_game.start_check}), then runs its events. A plan
    with no [start] and no [retries] is one attempt with no reload, so a failed
    bank leaves Pokémon HOME open, unsaved, for a look. Its daemons' keep-awake
    is left as given: the HOME menu and Pokémon HOME have no camera to nudge,
    and the series does not wake its screen with the stick ([wake_screen]
    false). Every plan is checked ({!Plza_bank_home.Bank_home_game.check_plan})
    before the console moves. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** [run_series ~program ~options ~viewport plan_dir flags]: loads the gift
    catalog and today's UTC date ({!Plza_checkpoint_series.Gift_inputs}), builds
    the catalog moves ({!Plza_bank_home.Catalog_moves.of_catalog}), and runs
    {!Plza_checkpoint_series.Checkpoint_series.run_series} with bank-home's
    attempts; [program] is run.json's program fields. *)

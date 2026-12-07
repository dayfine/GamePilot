(** plza.claim-gifts' checkpoints on the Switch
    (Plza_checkpoint_series.Checkpoint_series), each attempt through
    {!Plza_claim_gifts.Live_gift_steps.game}: the PLZA readers' templates
    uploaded, then the plan's events, the first of which reads its start (the
    main menu and the party). Its plan has no [start] and no [retries]: one
    attempt, with no reload, which would lose the gifts not yet saved. *)

val guide_blocks : (string * (unit -> (string, string) result)) list
(** Program-specific guide blocks for [plza.claim-gifts], by block name
    ([gifts]: the gift catalog table). *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Loads the gift catalog, today's UTC date and the Internet gift name
    templates for [options]' language ({!Plza_checkpoint_series.Gift_inputs}),
    then {!Plza_checkpoint_series.Checkpoint_series.run_series} with
    claim-gifts' attempts; [program] is run.json's program fields. *)

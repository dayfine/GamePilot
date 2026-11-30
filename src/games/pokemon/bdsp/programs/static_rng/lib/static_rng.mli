(** Checkpoint program [bdsp.static_rng] for BDSP static legendary RNG
    manipulation on the Switch.

    Supports both Ramanas Park slate-chamber legendaries
    ({!Bdsp_rng.Static_targets.Ramanas_slate_chamber}, running the [0PK -> 1PK]
    pedestal-to-chamber workflow) and Sinnoh standing static encounters
    ({!Bdsp_rng.Static_targets.Standing_at_encounter}, skipping slate insertion
    and chamber re-identification to trigger directly from the saved spot). New
    static targets and locations plug in through {!Bdsp_rng.Static_targets.all}
    and {!Static_rng_workflow} without changing this program entry point.

    GamePilot's own program wiring {!Static_rng_options},
    {!Static_rng_workflow}, {!Pedestal_seed_finder},
    {!Bdsp_blink_rng.In_chamber_reidentifier},
    {!Bdsp_blink_rng.Static_rng_trigger},
    {!Bdsp_readers.Shiny_encounter_detector}, {!Bdsp_actions.Game_entry}, and
    {!Switch.Game_entry}. *)

val run :
  picture:Wire.box ->
  frame_dir:string option ->
  ?options:Run_options.t ->
  unit ->
  bool * string
(** Runs [bdsp.static_rng] in the active effect session over [picture] with
    checked [options], cutting the player's eye templates at run time
    ({!Eye_template_capture}) and saving post-intro frames to [frame_dir] when
    given. Returns [(passed, summary_line)]. *)

val run_action :
  log:(string -> unit) ->
  picture:Wire.box ->
  options:Run_options.t ->
  (unit, Engine_run.Failure.cause) result
(** Runs [bdsp.static_rng] as a checkpoint action, its frame folder from
    {!Bdsp_checkpoint_series.Static_rng_frame_dir.load}, returning an
    {!Engine_run.Failure.cause} on an exhausted hunt. *)

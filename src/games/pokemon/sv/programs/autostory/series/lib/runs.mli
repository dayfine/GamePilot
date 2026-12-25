(** Run SV AutoStory through the shared Switch series and checkpoint runner. A
    run starts in the game where its first checkpoint begins, or on HOME with
    that game open; the new game's checkpoint starts the game from HOME itself.
*)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** The checkpoint id and title for the guide. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Loads the selected plans and prompt asset before claiming the console, and
    checks the whole folder's ride abilities ({!Ability_gate}). A first attempt
    that does not follow a pass checks on HOME that the run's game
    ([--options game]) runs, and may start there with the game open. *)

val replay :
  ?reload:bool ->
  ?save_end:bool ->
  ?check_game:bool ->
  ?new_probes:Replay.new_probes ->
  ?new_templates:Replay.new_template list ->
  string ->
  string ->
  string list ->
  (int, string) result
(** Replay a checkpoint from its series wire log, including the initial-screen
    check and failure-frame request, with the run's options given as [key=value]
    args (the registry's: [game], [starter], [language], [look], [name]). Pass
    [~reload:true] when the wire log was recorded after a save reload (e.g.
    verification run 2/3 or a retry), and [~save_end:true] when it was recorded
    with [--save-after-pass]. Returns the checkpoint outcome when the wire
    requests agree. Pass [~check_game:true] when the log was recorded with a
    live first attempt's check that the run's game runs ({!Switch.Running_game},
    on HOME), which a checkpoint past 00.00-new-game makes when it does not
    reload; logs recorded before that check leave it out. *)

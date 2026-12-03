(** Run SV AutoStory from its declared in-game start through the shared
    testing-mode Switch series and checkpoint runner. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** The checkpoint id and title for the guide. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Load the selected plans and prompt asset before claiming the console. The
    pre-save opening can only be attempted once per prepared start. *)

val replay :
  ?reload:bool ->
  ?save_end:bool ->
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
    requests agree. *)

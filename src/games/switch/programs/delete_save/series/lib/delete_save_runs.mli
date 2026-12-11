(** Series runner for [switch.delete-save] over {!Live_run.Switch_series}. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** Reads a checkpoint's [(id, title)] from [plan_dir] for guide generation. *)

val run_series :
  read_icon:(string -> (string, string) result) ->
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Runs the [switch.delete-save] plan folder; loads the target game's icon via
    [read_icon] from [--options game=GAME]. *)

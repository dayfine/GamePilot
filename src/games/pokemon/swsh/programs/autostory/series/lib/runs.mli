(** Run SwSh AutoStory checkpoints on the Switch through the shared series
    runner and replay them from recorded wire logs. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** The checkpoint id and title for the guide. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Load the selected SwSh plans and run them on the Switch. *)

val replay :
  ?save_end:bool -> string -> string -> string list -> (int, string) result
(** Replay a SwSh checkpoint from its series wire log. *)

(** The kept folder ($GAMEPILOT_KEPT, else [~/.local/share/gamepilot/kept]): a
    [<run name>/] folder per run with something worth keeping
    ({!Runs_gc_policy.kept_names}), saved from its run folder. The runs cleanup
    removes only a failure's, in time ({!Runs_gc_policy.kept_plan}). *)

val default_dir : unit -> string
(** $GAMEPILOT_KEPT, else [~/.local/share/gamepilot/kept]. *)

val saved : kept_dir:string -> run:string -> string list
(** The names already in the run's kept folder; none when it has none. *)

val save :
  kept_dir:string -> run_dir:string -> string list -> (unit, string) result
(** Saves the named files of [run_dir] into its kept folder, each under a
    temporary name and then renamed, so a name there is a whole file. A
    {!Runs_gc_policy.written_once} file shares the run folder's bytes (a hard
    link, or a copy where it cannot be linked); any other is copied. *)

val save_run : kept_dir:string -> run_dir:string -> (unit, string) result
(** Saves all of the run folder's {!Runs_gc_policy.kept_names}; nothing when it
    has none. *)

val pin :
  kept_dir:string -> run_dir:string -> why:string -> (unit, string) result
(** Keeps the run's kept folder for good: saves the run folder's records and
    whatever of it is worth keeping (nothing more when it is gone), and writes
    [why] to {!Runs_gc_policy.pin_name} there. [Error] with nothing kept. *)

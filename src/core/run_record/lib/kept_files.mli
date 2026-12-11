(** The kept folder ($GAMEPILOT_KEPT, else [~/.local/share/gamepilot/kept]): a
    [<run name>/] folder per run with something worth keeping
    ({!Runs_gc_policy.kept_names}), copied from its run folder. Nothing deletes
    it. *)

val default_dir : unit -> string
(** $GAMEPILOT_KEPT, else [~/.local/share/gamepilot/kept]. *)

val saved : kept_dir:string -> run:string -> string list
(** The names already in the run's kept folder; none when it has none. *)

val save :
  kept_dir:string -> run_dir:string -> string list -> (unit, string) result
(** Copies the named files of [run_dir] into its kept folder, each written under
    a temporary name and then renamed, so a name there is a whole copy. *)

val save_run : kept_dir:string -> run_dir:string -> (unit, string) result
(** Copies all of the run folder's {!Runs_gc_policy.kept_names}; nothing when it
    has none. *)

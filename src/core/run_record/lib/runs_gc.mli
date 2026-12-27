(** The runs folder's cleanup on disk (gamepilot runs gc, and after a run's
    finish): reads each run folder's facts, plans with {!Runs_gc_policy}, packs
    wire logs, and copies kept files then deletes; {!run} then cleans the kept
    folder ({!Kept_gc}). Of the runs folder, only run folders are looked at: a
    real directory (not a symlink) whose name [is_run] accepts or that holds a
    run.json; dot-folders never. *)

type options = private {
  runs_dir : string;
  kept_dir : string;
  ttl : Runs_gc_policy.ttl;
  budget_bytes : int option;
      (** The size the runs folder is to fit in ({!Runs_gc_policy.evict}). *)
  apply : bool;  (** False: a dry run that only counts. *)
  is_run : string -> bool;
}
(** Where and how to clean up; built with {!make}. *)

val make :
  ?ttl:Runs_gc_policy.ttl ->
  ?budget_bytes:int ->
  ?apply:bool ->
  runs_dir:string ->
  kept_dir:string ->
  is_run:(string -> bool) ->
  unit ->
  options
(** The limits default to {!Runs_gc_policy.default_ttl}, with no budget; [apply]
    to false. *)

val bytes_per_gib : float
(** The bytes of a GiB, the unit of {!report_line}. *)

type report = {
  packed : int;  (** Folders whose wire log is packed. *)
  heavy : int;  (** Folders whose bulk goes. *)
  whole : int;  (** Folders that go. *)
  kept : int;  (** Kept folders that go ({!Runs_gc_policy.kept_plan}). *)
  bytes : int;  (** What goes, in bytes; a dry run counts no packing. *)
  over : int;  (** The bytes the folder is still over its budget. *)
  unended : int;  (** Run folders left alone: their run has no end yet. *)
  errors : string list;  (** A folder each, left as it was. *)
}
(** What a cleanup packed and deleted, or would. *)

val ended_s : now_s:float -> string -> float option
(** When the run in the folder ended: run.json's [ended_ms] once it has a
    [result], else the folder's newest mtime, as with no run.json; with no
    result, {!Runs_gc_policy.end_of_idle} of that mtime; none for a run.json
    that does not parse. *)

val run : options -> now_s:float -> (report, string) result
(** [Error] only when the runs folder cannot be listed. *)

val report_line : apply:bool -> report -> string
(** One line: GiB freed (or that would be), folder and log counts, errors. *)

val auto_interval_s : float
(** Six hours. *)

val auto : runs_dir:string -> is_run:(string -> bool) -> string option
(** The cleanup with the default TTLs and kept folder, at most once per
    {!auto_interval_s} (the mtime of [<runs_dir>/.gc-stamp]), unless
    $GAMEPILOT_RUNS_GC is [off]: the line to log when it packed or deleted
    something, or failed. *)

val after_run :
  runs_dir:string -> run_dir:string -> is_run:(string -> bool) -> string list
(** At a run's finish: its kept files copied to the kept folder
    ({!Kept_files.save_run}), then {!auto}. The lines to log; a failure is one
    of them, never an error of the run's. *)

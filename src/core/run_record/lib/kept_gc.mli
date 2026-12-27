(** The kept folder's cleanup on disk: reads each kept folder's facts and
    removes those {!Runs_gc_policy.kept_plan} names. Only real directories are
    looked at, dot-folders never. *)

type report = {
  folders : int;  (** Kept folders that go. *)
  bytes : int;  (** What they hold, in bytes. *)
  errors : string list;  (** A folder each, left as it was. *)
}
(** What a cleanup removed, or would. *)

val run :
  runs_dir:string ->
  kept_dir:string ->
  ttl:Runs_gc_policy.ttl ->
  apply:bool ->
  now_s:float ->
  report
(** Removes the kept folders past their time ([apply] false: only counts);
    nothing when there is no kept folder yet. A run folder counts as gone when
    it is at this call: {!Runs_gc} calls it after the run folders' own steps, so
    a dry run, which leaves those folders in place, can count fewer. *)

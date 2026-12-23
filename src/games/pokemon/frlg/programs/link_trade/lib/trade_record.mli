(** What a link trade leaves on disk ({!Run_record}): story.log, the watch plan
    of the console that failed, run.json, summary.txt and the RESULTS.tsv row.
*)

type t
(** One run's folder and its {!Trade_report}. *)

val start :
  runs_dir:string ->
  log:(string -> unit) ->
  Run_record.info ->
  string list ->
  (t, string) result
(** A new run folder, named on [log], and a report over these steps. *)

val dir : t -> string
(** The run folder. *)

val report : t -> Trade_report.t
(** The run's report, not yet shown. *)

val log : t -> string -> unit
(** The line to the run's log and to story.log. *)

val finish : t -> (unit, string) result -> (unit, string) result
(** Writes how the run ended, at the step the report says failed, and returns
    the result unchanged. *)

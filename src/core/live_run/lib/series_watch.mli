(** A checkpoint series' record ({!Series_record}) where the hub reads it:
    [<registry>/series/<id>.json], beside the daemons' entries, rewritten whole
    at each change (written aside, then renamed, so the hub never reads half of
    it). With it the hub lists the series as one entry, serves its page at
    [/series/ID/] and passes that page through to the daemon of the run going
    (docs/design/Watch-Page.md, One page per series). The series' daemons
    (Series_daemons) start it once and tell it of each run; without a watch page
    every call is a no-op. *)

type t
(** A series' record and where it is written; nothing without a watch page. *)

val with_sequence : Series_record.sequence_step -> (unit -> 'a) -> 'a
(** Runs [f] with [step] attached to any series started inside [f], naming each
    series ["<seq_id>-<step>"] so repeated steps do not overwrite one another.
*)

val with_endings : (unit -> 'a) -> 'a * Run_record.ending list
(** Runs [f] and gives the endings of the runs that ended inside it, in order,
    with or without a watch page: how a queue (Queue_command) learns why a run
    failed. *)

val start :
  Daemon_process.watch option ->
  Run_record.info ->
  mode:string ->
  string list ->
  t
(** The series of the given checkpoints, in run order, all to come; its id is
    ["<date>-<from>-<to>-<pid>"], the runner's pid. *)

val id : t -> string option
(** None without a watch page. *)

val file : registry:string -> string -> string
(** The record of the series with that id. *)

val run_started : t -> Run_record.run -> n:int -> unit
(** Run [n] of a checkpoint started in its folder: {!Series_record.begin_run}.
*)

val run_ended : t -> Run_record.run -> Run_record.ending -> unit
(** That run ended: {!Series_record.end_run}. *)

val finished : t -> passed:bool -> unit
(** The series ended: {!Series_record.finish}. *)

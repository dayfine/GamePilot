(** What the watch page shows of a checkpoint series
    ([gamepilot run --from --to]) as one run (docs/design/Watch-Page.md, One
    page per series): each checkpoint's state, runs and times, the run going
    now, and the series' end. Each run has its own daemon, so no daemon knows
    the series: the runner keeps this record and {!Series_watch} writes it where
    the hub reads it. Pure; the caller gives the clock (Unix ms). *)

(** Where a listed step stands when a series starts. *)
type listed_state =
  | Done  (** It passed. *)
  | Running  (** This series runs it. *)
  | Waiting  (** Its turn has not come, or comes again. *)
  | Out_of_tries  (** Its budget is spent without a pass. *)

type listed_step = {
  title : string;  (** What a person reads for it. *)
  checkpoint : string;  (** The checkpoint it runs. *)
  state : listed_state;  (** Where it stands. *)
  tries : int;  (** Tries counted before this series. *)
  budget : int;  (** The tries it gets in all. *)
}
(** One step of the list a series is part of. *)

type sequence_step = private {
  seq_id : string;  (** Unique execution ID of the sequence run. *)
  sequence_id : string;  (** Sequence definition ID from the spec file. *)
  title : string;  (** Human-readable sequence title. *)
  step : int;  (** 1-based step index within the sequence. *)
  total_steps : int;  (** Total number of steps in the sequence. *)
  iteration : int;  (** 1-based iteration index. *)
  total_iterations : int;  (** Total number of iterations. *)
  program : string;  (** Registered program ID for this step. *)
  options : (string * string) list;  (** Resolved option pairs for this step. *)
  listed : listed_step list;
      (** The whole list in order, for the page to show; empty shows none. *)
}
(** Context of a sequence step when a series runs inside a program sequence. *)

val sequence_step :
  ?listed:listed_step list ->
  seq_id:string ->
  sequence_id:string ->
  title:string ->
  step:int ->
  total_steps:int ->
  iteration:int ->
  total_iterations:int ->
  program:string ->
  options:(string * string) list ->
  unit ->
  sequence_step
(** A step's context, with no list unless [listed] gives one. *)

type t
(** One series' record. *)

val create :
  id:string ->
  pid:int ->
  ?sequence:sequence_step ->
  Run_record.info ->
  mode:string ->
  started_ms:int ->
  string list ->
  t
(** The series [id] of the runner [pid] (the hub lists it while that process
    lives), its checkpoints in run order, all to come. *)

val begin_run : t -> Run_record.run -> n:int -> t
(** Run [n] of a checkpoint (its attempt from the run's [attempt], 1 without)
    starts in its run folder: the checkpoint is current and the run is the one
    going. A checkpoint the series did not list (a generated one) goes after the
    current one. *)

val end_run : t -> Run_record.run -> Run_record.ending -> now_ms:int -> t
(** The run ended: its result, and no run going until the next starts. *)

val finish : t -> passed:bool -> now_ms:int -> t
(** The series ended: the current checkpoint passed or failed, and after a
    failure the checkpoints to come are skipped. *)

val id : t -> string
(** The id {!create} was given. *)

val to_json : t -> Yojson.Safe.t
(** The record the hub serves ([/series/ID/series.json]): the series' fields
    (with run.json's program fields), ["result"] ([running], [pass] or [fail]),
    ["run"] (the run going, absent between runs) and ["checkpoints"]. *)

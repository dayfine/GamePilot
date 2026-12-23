(** A queue run as a person follows it (docs/design/Queue-Runner.md, "Whether a
    queue runs"): the queue file's entries in order, each with where it stands,
    and whether anything still runs the queue. Pure: the caller reads the files,
    processes and claims. *)

(** Where a queue run stands. *)
type state =
  | Running  (** Its producer is alive. *)
  | Finished  (** Every entry passed or ran out of tries. *)
  | Stopped of string  (** It stopped, and why. *)
  | Not_running  (** Entries are left and nobody runs them: it was killed. *)

(** Where an entry, or one of its follow-up steps, stands. *)
type entry_state =
  | Done  (** Passed, with its follow-ups. *)
  | Running_now  (** What the live queue runs. *)
  | Waiting  (** Its turn has not come, or comes again. *)
  | Out_of_tries  (** Its budget is spent without a pass. *)
  | Stopped_here  (** What the stopped queue was running. *)

type follow_up = {
  step : Queue_format.step;  (** What it runs. *)
  state : entry_state;  (** Where it stands. *)
}
(** One [on_pass] step of an entry. *)

type entry = {
  id : string;  (** The entry's id. *)
  title : string;  (** Its title, or its id. *)
  step : Queue_format.step;  (** What each try runs. *)
  state : entry_state;  (** Where it stands. *)
  tries : int;  (** Tries counted so far. *)
  budget : int;  (** The tries it gets in all its rounds. *)
  follow_ups : follow_up list;  (** Its [on_pass] steps, in order. *)
}
(** One entry of the queue. *)

type t = {
  run_id : string;  (** The run's folder. *)
  queue_id : string;  (** The queue file's id. *)
  title : string;  (** The queue file's title. *)
  state : state;  (** Where the run stands. *)
  entries : entry list;  (** In file order. *)
  saved_s : float;  (** When its progress was last saved, Unix seconds. *)
  console : string option;  (** The console it holds, when known. *)
  series_id : string option;  (** The live run's series, when one is going. *)
  run_folder : string option;
      (** The name of that series' run folder going now; none between runs. *)
  inner_run_id : string option;
      (** The other queue run that runs its current entry ({!with_inner_run}).
      *)
}
(** A queue run. *)

type process = {
  pid : int;  (** Its process id. *)
  age_s : int;  (** Seconds since it started. *)
}
(** A process that is running. *)

val process_of_ps_line : string -> process option
(** A line of [ps -o pid=,stat=,etime=]; [None] for a zombie or another text. *)

val wrote : process -> now_s:float -> saved_s:float -> bool
(** Whether the process can have saved a file at [saved_s]: one that started
    later got a dead producer's pid. *)

val make :
  run_id:string ->
  saved_s:float ->
  alive:bool ->
  Queue_format.t ->
  Queue_state.t ->
  t
(** The queue file joined with its progress; no console and no series yet. *)

val live_entries : Queue_format.t -> Queue_state.t -> entry list
(** The entries as {!make} gives them while the queue runs. *)

val with_inner_run : t list -> t -> t
(** A running queue with no series of its own, such as a list whose producer
    runs each item as a queue, takes the series and console of the other running
    queue at the same checkpoint. No link when several match, going or between
    runs, or when both consoles are known and differ. *)

val in_order : t list -> t list
(** Running queues first, one that runs another before it, then the last saved
    first. *)

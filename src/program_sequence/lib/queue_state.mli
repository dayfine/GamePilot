(** A queue run's progress (docs/design/Queue-Runner.md, Progress and resume):
    each entry's status, rounds and tries, which step comes next, and an outcome
    applied. An entry is consumed only when it passes (with its follow-ups) or
    spends its budget. Pure: JSON, no files. *)

(** Where an entry stands. *)
type status =
  | Pending  (** Tries left. *)
  | Following of int  (** Passed; its [on_pass] step of this index is next. *)
  | Passed  (** Passed and its follow-ups done. *)
  | Spent  (** Its last round ended without a pass. *)

type entry_state = {
  id : string;  (** The entry's id. *)
  status : status;  (** Where it stands. *)
  rounds_done : int;  (** Rounds whose attempts are used. *)
  tries_in_round : int;  (** Misses in the current round. *)
  tries : int;  (** Runs counted, in all. *)
}
(** One entry's progress. *)

type t = {
  run_id : string;  (** This run of the queue. *)
  queue_id : string;  (** The file's id. *)
  entries : entry_state list;  (** In file order. *)
  stopped : string option;  (** Why the last run stopped, if it did. *)
  pid : int option;
      (** The process running the queue, or the last one that did: how a reader
          tells a killed queue from a running one. *)
}
(** The progress file. *)

(** What runs next. *)
type action =
  | Try of Queue_format.entry  (** One attempt of the entry. *)
  | Follow_up of Queue_format.entry * int
      (** The entry's [on_pass] step of that index. *)
  | Finished  (** Every entry passed or spent. *)

(** How a run ended. *)
type outcome =
  | Pass  (** It passed. *)
  | Miss  (** It failed for one of the queue's [miss_reasons]. *)
  | Hard of string  (** Any other failure: the queue stops. *)
  | Stop_asked  (** Stopped by a person: nothing counted. *)

val init : run_id:string -> Queue_format.t -> t
(** Every entry pending, no tries. *)

val run_by : pid:int -> t -> t
(** The progress as process [pid] saves it. *)

val next : Queue_format.t -> t -> action
(** The next run: a follow-up still owed, else in the first group not done the
    first pending entry with the fewest rounds done, else [Finished]. *)

val step_of : action -> Queue_format.step option
(** The checkpoint an action runs. *)

val record : Queue_format.t -> t -> action -> outcome -> t
(** The outcome of [action] applied: a pass starts the follow-ups (or passes the
    entry), a miss counts a try (and a round, and spends the entry after its
    last), a hard failure only sets [stopped]. A failed follow-up stops the
    queue at that follow-up. *)

val classify :
  miss_reasons:string list -> exit:int -> endings:string list -> outcome
(** A run's outcome from its exit code and its runs' failure texts
    ([at: reason], in order): 0 is a pass; a failure whose last text contains a
    miss reason is a miss; anything else is hard, with that text. *)

val stopped_with : t -> string -> t
(** [stopped] set to the reason. *)

val resumed : t -> t
(** Ready to run again: [stopped] cleared. *)

val summary : t -> string
(** One line per entry: id, status, rounds and tries. *)

val to_json : t -> Yojson.Safe.t
(** The progress file's JSON. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** Reads {!to_json}'s JSON back. *)

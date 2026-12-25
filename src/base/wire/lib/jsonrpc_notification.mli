(** JSON-RPC notifications, messages no one answers: [frame], [gap],
    [batch_done], [stop] and [keepawake] from the daemon, [watch.plan],
    [watch.log], [watch.run] and [watch.counters] from the program. Moved
    unchanged out of {!Jsonrpc}, which reads and writes the envelope around
    them. *)

type json = Yojson.Safe.t
(** A notification's method or params. *)

type gap = { from_seq : int; to_seq : int; from_t_ms : float; to_t_ms : float }
(** A [gap] notification (v1.21): frame sequence numbers [from_seq..to_seq]
    (inclusive) were missed while an [every] probe was subscribed, between the
    frame captured at [from_t_ms] and the next frame captured at [to_t_ms]. *)

(** A message no one answers. *)
type notification =
  | Frame of { load : int; frame : Probe_result.frame }
      (** [frame], from the daemon: the subscribed probes' results on a new
          frame, and how many loads had succeeded when it was taken *)
  | Gap of gap
      (** [gap], from the daemon: skipped frames under [delivery: "every"] *)
  | Batch_done of Command.batch_done
      (** [batch_done], from the daemon: a submitted batch has run *)
  | Watch_plan of Watch.plan
      (** [watch.plan], from the program: its checkpoint's events *)
  | Watch_log of string  (** [watch.log], from the program: one log line *)
  | Watch_run of Watch_run.t
      (** [watch.run], from the program: its chain of checkpoints *)
  | Watch_counters of Watch.counter list
      (** [watch.counters], from the program: live key-value counters *)
  | Watch_boxes of Watch.boxes
      (** [watch.boxes], from the program: what it sees, drawn on the page *)
  | Stop of string
      (** [stop], from the daemon: someone pressed Stop on the watch page, for
          this reason *)
  | Keepawake of { key : string; idle_ms : int }
      (** [keepawake], a daemon line of the wire log: it pressed [key] to keep
          the console awake after [idle_ms] with no input *)

val notification_of_params : json -> json -> (notification, string) result
(** [notification_of_params params method]: the notification [method] names,
    read from its params; an unknown method or malformed params is an [Error].
*)

val json_of_notification : notification -> (string * json) list
(** The notification's [method] and [params] fields, as
    {!notification_of_params} reads them. *)

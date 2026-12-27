(** Replay handler: runs a program against a recorded wire log
    ([protocol/v1/14-wire_log.line.json] format) instead of the daemon.

    Daemon output is fed to the program in log order, its clock the log's
    [t_ms]. Each message the program sends must match the log's next client
    message (a new probe or template upload only if allowed, {!new_probes},
    {!new_template}), and the program may not read output the daemon logged
    after a message it has not sent: else a {!Divergence}. A log of several
    clients replays its first client. Pure. *)

exception Divergence of string
(** Names the log line and what the program and the log each did. *)

type log
(** A parsed wire log ready for {!run} or {!run_with_backend}. *)

(** Whether the program may subscribe probes the recording never had. They read
    missing in the log's frames, so a test that allows them names exactly which
    ids are new since its log. *)
type new_probes = Request_match.new_probes =
  | Refused  (** The default: a subscribe asks for the log's probes, no more. *)
  | Allowed of string list
      (** Also probes with these ids, in a subscribe whose logged one does not
          name them (and their unsubscribe). A run that ends must have
          subscribed each. *)

type new_template = New_templates.template = { name : string; png : string }
(** A template upload the recording never had, allowed by [name] with its PNG
    bytes; the replay answers it itself. None by default; never one the log
    uploads already, and a run that ends must have uploaded each. *)

val log_of_lines : string list -> (log, string) result
(** One JSON object per line; blank lines are skipped. The first bad line is an
    [Error] naming its line number. *)

val log_of_file : string -> (log, string) result
(** {!log_of_lines} of the file's lines, plain or packed
    ({!Repo_io.Gzip_file.contents}). *)

val run :
  ?new_probes:new_probes ->
  ?new_templates:new_template list ->
  log ->
  (unit -> 'a) ->
  'a
(** Runs the program against the log. Raises {!Divergence} (also when the
    program returns with client messages unsent or an allowed probe or template
    never used, unless a wait timed out at a recorded point), or
    [Effects.Disconnected] when the program waits past the end of the log. *)

val run_with_backend :
  ?new_probes:new_probes ->
  ?new_templates:new_template list ->
  log ->
  (Wire.backend -> 'a) ->
  'a
(** {!run}, the program given the [backend] of the log's recorded [hello] reply
    (where the game picture sat in the frame), as [Session.run_with_backend]
    gives it live. *)

val check_with_backend :
  ?new_probes:new_probes ->
  ?new_templates:new_template list ->
  log ->
  (Wire.backend -> ('a, string) result) ->
  ('a, string) result
(** Run a result-returning checkpoint and report divergence, disconnection, stop
    and daemon errors as values. *)

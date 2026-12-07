(** Chaining state across a series of checkpoints and their trials.

    A series starts cold (not continuing from a pass). Once a checkpoint or
    round passes, the next one continues directly from that pass. A run is
    already at its start only on the first trial and first attempt when
    continuing directly from a pass; cold starts, retries ([attempt > 1]), and
    later trials ([trial > 1]) are not. *)

type 'a item = {
  value : 'a;  (** The checkpoint being run (its id or plan). *)
  next : 'a option;
      (** The next checkpoint in the series, or [after] for the last. *)
  continuing_from_pass : bool;
      (** [true] when the immediately preceding checkpoint in the series passed.
      *)
}
(** Position of one checkpoint in a series. *)

type trial = {
  number : int;  (** Trial number, starting at 1. *)
  continuing_from_pass : bool;
      (** [true] when the checkpoint or round continues directly from a passing
          checkpoint or round. *)
  passes_so_far : int;
      (** Passing trials already completed for this checkpoint before this trial
          ([0] on trial 1). *)
}
(** Context for one trial of a checkpoint. *)

val already_at_start :
  continuing_from_pass:bool -> trial:int -> attempt:int -> bool
(** [already_at_start ~continuing_from_pass ~trial ~attempt] is [true] only when
    [continuing_from_pass] holds and [trial = 1] and [attempt = 1]. Cold starts,
    retries ([attempt > 1]), and later trials ([trial > 1]) return [false]. *)

val trial_already_at_start : trial -> attempt:int -> bool
(** [trial_already_at_start t ~attempt] is {!already_at_start} for trial [t] and
    [attempt]. *)

val needs_reload : trial -> attempt:int -> bool
(** [needs_reload t ~attempt] is [true] when this trial or attempt must reload
    the checkpoint's start save before running: any trial after the first
    ([t.number > 1]) or any retry attempt ([attempt > 1]). *)

val should_save_end :
  policy:Engine_run.Checkpoint_trials.policy ->
  save_after_pass:bool ->
  trial ->
  bool
(** Whether this trial saves in-game at a passing end: with [save_after_pass],
    on the policy's last trial when passing it meets [passes_needed]. Earlier
    trials never save, so later ones reload the same start save. *)

val run_chain : ?after:'a -> 'a list -> ('a item -> bool) -> bool
(** [run_chain ?after items f] runs [f] on each item in order until one returns
    [false]; [true] when all passed. Every item but the first is
    [continuing_from_pass]; each item's [next] is the following one, or [after]
    for the last. *)

val run_trials :
  Engine_run.Checkpoint_trials.policy ->
  continuing_from_pass:bool ->
  trial:('r -> Engine_run.Checkpoint_trials.run) ->
  (trial -> ('r, string) result) ->
  Engine_run.Checkpoint_trials.verdict * 'r list
(** [run_trials policy ~continuing_from_pass ~trial run] runs trials [1, 2, ...]
    through {!Engine_run.Checkpoint_trials.until_decided}, passing each trial's
    {!trial} context to [run]. *)

val run_attempts :
  retries:int ->
  attempt_of:('r -> Engine_run.Checkpoint_trials.attempt) ->
  (int -> 'r) ->
  Engine_run.Checkpoint_trials.attempt_verdict * 'r
(** [run_attempts ~retries ~attempt_of run] runs attempts [1, 2, ...] through
    {!Engine_run.Checkpoint_trials.attempts} until an attempt passes, fails with
    [repeats = true], or [retries + 1] attempts have run. Returns the final
    verdict and the last attempt's result. *)

val verdict_outcome :
  ?note:string ->
  id:string ->
  Engine_run.Checkpoint_trials.verdict ->
  bool * string option
(** [verdict_outcome ?note ~id verdict] turns a checkpoint's trial verdict into
    [(passed, line)], where [line] is the [[Checkpoints]] summary line for
    [Checkpoint_passed] (with optional trailing [note]) or [Stopped], and [None]
    for [Run_again]. *)

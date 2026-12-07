(** How often one checkpoint runs from its start state, how many runs must pass,
    when to stop early, and whether a passing end becomes the next start.

    Ported from the fork's [frlg/lean]
    ([Pokemon/AutoStory/Engine/Pokemon_StorySavePolicy.h],
    [Pokemon_StoryVerifyRuns.{h,cpp}]), without its reproduction mode; it adds a
    hard stop, keeps a 2-of-3 verified end, and saves a passing end in-game in
    either mode ({!Runner.Make.run}'s [save_end]). *)

type mode = Testing | Verification

val mode_of_string : string -> mode option
(** ["testing"] or ["verification"]. *)

val mode_to_string : mode -> string

type policy = {
  runs : int;  (** Runs of the checkpoint, each from its start state. *)
  passes_needed : int;
  keeps_end : bool;
      (** On mGBA, the last passing run's end state becomes the next
          checkpoint's start state (verification only, so a testing pass never
          replaces one a verification kept). Not the in-game save. *)
}

val policy : ?runs:int -> mode -> (policy, string) result
(** Testing: [runs] (default 1), one must pass. Verification: [runs] (default
    3), two must pass. An error when [runs] is below 1 or below the passes
    needed. *)

(** How one run ended. *)
type run =
  | Passed
  | Failed of { at : string; repeats : bool }
      (** [at] names where it failed (["#3 talk_clerk"], or the handler's error
          for a run that broke off); [repeats]: another run would fail the same
          way. *)

type verdict =
  | Run_again
  | Checkpoint_passed of { passes : int; runs : int }
  | Stopped of string  (** Why the checkpoint did not pass. *)

val verdict : policy -> run list -> verdict
(** The verdict after these runs (oldest first): stopped when the last two
    failed at the same step or the last one repeats, passed or stopped once
    every run ran, else run again. *)

val until_decided :
  policy ->
  trial:('r -> run) ->
  (int -> ('r, string) result) ->
  verdict * 'r list
(** Runs [n] = 1, 2, ... until the {!verdict} is no longer [Run_again]: the
    verdict and the runs, oldest first. [trial] reads a run's outcome. A run
    that could not happen ([Error], e.g. no folder for its record) stops the
    checkpoint with that error, the runs before it kept. *)

(** {1 Attempts within a run}

    A run whose plan allows [retries] is up to [retries + 1] attempts, each from
    the checkpoint's start, for a checkpoint that depends on battle luck. The
    run passes when an attempt passes; verification counts the run once. Not in
    the fork, whose verification loop has no retries. *)

type attempt = Attempt_passed | Attempt_failed of failure

and failure = {
  at : string;  (** Where it failed, as {!run}'s [at]. *)
  reason : string;  (** Why, e.g. ["mail_glitch_not_active: ..."]. *)
  repeats : bool;  (** Another attempt would fail the same way. *)
}

type attempt_verdict =
  | Attempt_again
  | Run_passed
  | Run_failed of { at : string; repeats : bool; why : string }
      (** [repeats]: the run's failure is not luck, so verification stops: the
          last attempt's failure repeats, or every attempt (more than one)
          failed at the same step for the same reason. *)

val attempts : retries:int -> attempt list -> attempt_verdict
(** The run's verdict after these attempts (oldest first): passed at the first
    pass, failed at once on a failure that repeats or when [retries + 1]
    attempts failed, else another attempt. *)

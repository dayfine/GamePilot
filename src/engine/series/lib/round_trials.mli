(** The checkpoint runner's rules for a repeating checkpoint (the plan's
    [repeat]): after each round, run another, go on (the goal holds) or stop. A
    round is one run of the checkpoint with its attempts; each passing round is
    saved, so a failed attempt goes back to the last round's save, and the goal
    is read after it.

    {!Engine_run.Repeat_until} is the same loop inside one session; this one
    decides between the series' runs, each with its own daemon. Not in the fork.
*)

type round =
  | Round_passed of { goal_met : bool }
      (** The round passed; whether the goal held after it. *)
  | Round_failed of string
      (** Out of attempts, or failed in a way that repeats: why. *)

type decision =
  | Next_round of int  (** Run this round (from 1). *)
  | Goal_met of { rounds : int }
  | Capped of { rounds : int }
      (** [max_rounds] rounds ran and that passes: testing with a grind cap, or
          a plan whose [rounds_are_enough]. *)
  | Stopped of string  (** Why the checkpoint did not pass. *)

val decide : max_rounds:int -> capped:bool -> round list -> decision
(** The decision after these rounds (oldest first). *)

val decision_to_string : decision -> string
(** ["round 3"], ["goal met after 3 rounds"], ["capped after 2 rounds"],
    ["stopped: goal not met after 20 rounds"]. *)

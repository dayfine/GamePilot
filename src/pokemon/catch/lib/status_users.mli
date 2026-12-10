(** The policy's status users ([status_setter], then [fallback_status_setter]):
    which one is left to put the foe to sleep or paralyse it, and the move it
    uses. One is given up once fainted (or refused by the game on a switch to
    it), out of PP (counted or read), out of [status_tries] (else
    {!max_status_misses}), or sure to faint on its switch-in ({!Member_hits});
    both are after {!max_status_blocks} blocks. A blocked status move (Taunt)
    sends its user out and back in: GamePilot's own, the fork handles no Taunt.
*)

val max_status_blocks : int
(** Blocks (4) after which the status users are given up: three switch-outs to
    clear a Taunt were tried. *)

val max_status_misses : int
(** Misses in a row (6) after which a status move is given up when the policy
    sets no [status_tries]: a move that missed six times in a row (Stun Spore
    lands 3 times in 4) is not landing, or is not the status move at all. *)

val needs_status : Catch_state.t -> bool
(** The foe reads healthy: a status move would land on it. *)

val live : Catch_state.policy -> Catch_state.t -> Catch_state.role_config option
(** The first status user not given up, or [None]. *)

val use :
  Catch_state.policy ->
  Catch_state.t ->
  Catch_state.role_config ->
  Catch_state.command
(** The status user's move (its [lasting_status_move] once it could move only
    {!Member_hits.few_moves} times more), or a switch to it; with that move
    blocked, a switch out to a member that can go in. *)

val given_up : Catch_state.policy -> Catch_state.t -> string option
(** When the policy has status users and none is left ({!live} is [None]), why
    each was given up, for the log; else [None]. *)

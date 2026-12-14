(** The catch policy: at each battle action menu, the next
    {!Catch_state.command} for the observed {!Catch_state.t}. Steps go safety
    first (limits, survival, a status cure ({!Status_cure}), reviving a fainted
    wall or chipper, setup and heavy chipping, a chip plan's safe move or False
    Swipe, status); the first the foe's HP and status ({!Foe_condition}) allow
    is taken, else a ball. It never switches to a fainted member nor picks a
    move out of PP or blocked (Taunt). *)

val decide : Catch_state.policy -> Catch_state.t -> Catch_state.command
(** Choose the next {!Catch_state.command} for the observed battle state. *)

val next_send_in : Catch_state.policy -> fainted:int list -> int option
(** First slot in [policy.send_in_order] not present in [fainted], or [None]
    when no healthy send-in remains. *)

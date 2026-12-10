(** The catch policy: at each battle action menu, the next
    {!Catch_state.command} a {!Catch_state.policy} gives for the observed
    {!Catch_state.t}. Steps are tried safety first (turn and ball limits, the
    active member's survival, setup and heavy chipping, a chip plan's safe move
    ({!Chip_choice}) or False Swipe, status),
    and the first whose command the foe's HP and status ({!Foe_condition}) allow
    is taken; else a ball. Losing a target is the worst outcome, so a ball
    stands in where no step can help. It never switches to a fainted member nor
    picks a move out of PP or blocked on the field (Taunt). *)

val decide : Catch_state.policy -> Catch_state.t -> Catch_state.command
(** Choose the next {!Catch_state.command} for the observed battle state. *)

val next_send_in : Catch_state.policy -> fainted:int list -> int option
(** First slot in [policy.send_in_order] not present in [fainted], or [None]
    when no healthy send-in remains. *)

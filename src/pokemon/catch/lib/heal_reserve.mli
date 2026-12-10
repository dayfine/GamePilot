(** When a catch holds its heals back: once balls are due a faint only brings
    the next party member in, which costs no turn, where a heal costs a ball.
    See [heal_reserve] in {!Catch_state.policy}. *)

val members_left : Catch_state.policy -> Catch_state.t -> int
(** Party members that can still fight: the active slot and
    [policy.send_in_order], less [state.fainted]. *)

val ball_phase : Catch_state.policy -> Catch_state.t -> status_due:bool -> bool
(** Balls are due: poison or burn hurts the foe each turn, or its HP is low
    ({!Foe_condition.hp_threshold}) and it is statused unless [status_due] is
    [false] (no status move left in use, or status not re-applied). *)

val holds_heals : Catch_state.policy -> Catch_state.t -> status_due:bool -> bool
(** [true] in the ball phase while more than [policy.heal_reserve] members can
    still fight; always [false] when [heal_reserve] is [None]. *)

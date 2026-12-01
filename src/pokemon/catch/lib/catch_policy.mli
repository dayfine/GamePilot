(** Pure decision policy for automated Pokémon catching.

    Evaluates a {!Catch_state.policy} against the current {!Catch_state.t} at
    each battle action menu using a fixed safety-first priority order:
    + Turn and ball limits (pause before Struggle or ball exhaustion).
    + Active member survival: at half HP or below, the first of
      [policy.medicines] the Bag still holds ({!Catch_state.Use_medicine});
      otherwise, when [active_hp_ratio] is known and below [hp_floor], heal or
      retreat to a healthy wall, falling back to {!Catch_state.Heal_active} when
      no healthy wall is available and [policy.heal_item] is set. While medicine
      is left the wall does not use its heal move. With [policy.heal_reserve]
      set, this step is skipped once balls are due (foe HP at or below
      threshold, and statused while a status move is still in use) as long as
      more party members than the reserve can still fight.
    + Optional heavy chipping via a healthy tank/bruiser before the first ball
      (when [foe_hp_ratio] is known and above [heavy_chipper.foe_hp_floor],
      applying status first when [require_status] is set).
    + HP chipping via a healthy False Swiper (when [foe_hp_ratio] is known and
      above threshold; applies status first when [require_status] is set). Uses
      [foe_hp_target] before the first ball and [foe_hp_rechip] after, so
      healing moves like Aqua Ring or Rest trigger re-chipping cleanly. With the
      False Swiper fainted or False Swipe out of PP, a statused foe in the red
      (a fifth of its HP or less) gets balls; any other foe above threshold
      pauses.
    + Status maintenance when [reapply_status] is enabled, [foe_status] is
      [Some Healthy], and [status_setter] or [fallback_status_setter] is still
      in use (not fainted, out of PP or given up; see below).
    + Ball throw (retreating a fragile [require_status] False Swiper to a
      healthy wall first when one is configured).

    Losing a target is the worst outcome, so balls stand in where another step
    cannot help: {!Catch_state.Heal_active} only with [policy.heal_item] (a
    member below its floor with no heal goes on with the steps below); at low
    foe HP a status move that just left the foe without a status gives way to
    balls (its user may be frozen or asleep); and at low foe HP no step pauses
    but the turn and ball limits.

    Status comes from [status_setter], or from [fallback_status_setter] once the
    first is fainted, out of PP or has left the foe without a status for
    [status_tries] turns in a row. When every configured status move was given
    up that way, a turn that needs status pauses with "status move has no effect
    on the foe" instead of trying again.

    {!decide} never emits {!Catch_state.Switch_to} for a slot in
    [state.fainted], nor a move in [state.moves_out] (the game would not use
    it): a role whose move is out is given up as a fainted one is (status,
    setup, heavy chip, False Swipe), and the wall's heal move gives way to
    medicine or {!Catch_state.Heal_active} as when its counted PP ran out. Each
    turn it reads the foe's HP and status ({!Foe_condition}) and takes the first
    step above whose command they allow; a ball when none has one. *)

val decide : Catch_state.policy -> Catch_state.t -> Catch_state.command
(** Choose the next {!Catch_state.command} for the observed battle state. *)

val next_send_in : Catch_state.policy -> fainted:int list -> int option
(** First slot in [policy.send_in_order] not present in [fainted], or [None]
    when no healthy send-in remains. *)

(** Reviving a fainted member the plan still needs: a status user while the foe
    needs a status and no other is left ({!Status_users}), or the False Swiper
    while the foe's HP is above the target. Not one that would faint again on
    its switch-in ({!Member_hits}); it comes back on the bench. *)

val command : Catch_state.policy -> Catch_state.t -> Catch_state.command option
(** A {!Catch_state.Revive} with the first of [policy.revives] the Bag holds, or
    [None]. *)

val revived_hp_ratio : string -> float
(** The HP ratio the named item revives to: full for a Max Revive, else half. *)

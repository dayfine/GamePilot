(** A status cure for our member on the field: paralysis and sleep cost it
    turns, so a foe's status move can stall the catch. The first of the policy's
    [status_cures] held that cures the read status is used, after the turn and
    ball limits and the survival step (heal or switch to the wall), before every
    other step ({!Catch_policy}). GamePilot's own: the fork's catch uses no
    item; its FRLG AutoStory battle cures our side's status
    (PokemonFRLG_AutoStoryBattlePolicy.cpp). A cure is a
    {!Catch_state.Use_medicine}, so the runner counts it as a heal and drops the
    HP baseline it measures the next hit from: a Full Restore cures and heals at
    once. *)

val cures : string -> Catch_state.foe_status -> bool
(** Whether the named item cures the status: Full Heal and Full Restore any;
    Parlyz Heal (Gen 3's name) or Paralyze Heal paralysis; Awakening sleep. An
    {!Catch_state.Other_status} (poison, burn or freeze, which a HUD badge may
    not tell apart) only by a cure-all; a name not known cures nothing. *)

val command : Catch_state.policy -> Catch_state.t -> Catch_state.command option
(** {!Catch_state.Use_medicine} of the first [status_cures] item held that cures
    [active_status]; [None] when our member is healthy, its status unread, or no
    cure for it is held. *)

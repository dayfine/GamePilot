(** A per-turn move schedule for the left battler of an SV battle (a single's
    lead, a double's left battler, {!Double_turn}): its [n]th move uses entry
    [n] of the schedule, and past the end the last entry, so [[0; 0; 3]] is slot
    0 twice (Torch Song, to raise Sp. Atk) then slot 3 (Snarl) from then on.
    GamePilot's own: the fork's battles mash A.

    The count is of moves the left battler chose, not of menus: a heal or a
    refused slot does not use an entry up. It is kept for the whole battle, not
    reset when a member is sent in: in a double the game steps cannot tell which
    side a sent-in member fills, so a reset could restart the schedule of a
    battler that never left, and once the lead has fallen the boosts the
    schedule built are gone with it anyway.

    A scheduled slot the game refuses (0 PP, Disabled) is not asked for again in
    the battle; the turn falls back to the shared script's slot ([moves], which
    rotates past refusals as before). *)

val wrap :
  turn:Double_turn.t ->
  schedule:int list ->
  unit Pokemon_battle.Battle.game_steps ->
  unit Pokemon_battle.Battle.game_steps
(** At the left battler's menu, the schedule's slot for this move first, then
    the slot the script asked for if the game refused it. The partner's menu and
    an empty [schedule] pass through unchanged. *)

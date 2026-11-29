(** The catch state a BDSP battle action menu shows, read once the HUD has
    settled.

    GamePilot's own module (not in the fork). The Fight/Pokémon/Bag/Run menu
    shows while the HP plates still slide in over the field: on console A
    (2026-11-29) the first menu frame read the sky behind the foe's bar as three
    tenths of HP left with the foe at 1 HP, so False Swipe came turn after turn.
    The bars count once they have read the same for a while with the menu up. *)

val read :
  settle_ms:float ->
  timeout_ms:int ->
  status_cycle_ms:int ->
  turn:int ->
  active_slot:int ->
  balls_thrown:int ->
  Effects.measurements ->
  Pokemon_catch.Catch_state.t option
(** [read ~settle_ms ~timeout_ms ~status_cycle_ms ~turn ~active_slot
     ~balls_thrown first], from the action menu's [first] frame: the state on
    the first frame on which both HP bars
    ({!Bdsp_readers.Battle_hud.foe_hp_ratio},
    {!Bdsp_readers.Battle_hud.player_hp_ratio}) have read the same for
    [settle_ms] with the menu up all along (0: [first] itself), with the foe's
    status sampled from there over [status_cycle_ms]
    ({!Battle_foe_status.sample}) and the counts the catcher keeps itself
    ([turn], [active_slot], [balls_thrown]); or [None] when the bars do not
    settle within [timeout_ms]. *)

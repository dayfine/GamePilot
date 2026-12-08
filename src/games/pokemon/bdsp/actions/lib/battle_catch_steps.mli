(** BDSP battle adapter for {!Pokemon_catch.Catch_runner}.

    GamePilot's own module (not in the fork): implements
    {!Pokemon_catch.Catch_runner.game_steps} over {!Effects}. Delegates battle
    endings to {!Battle_catch_end} (reporting [Caught] only when the received
    screen showed, never on a black screen or EXP panel alone) and backs out of
    zero-PP moves as {!Pokemon_catch.Catch_runner.Move_refused}. Never selects
    Run and pauses cleanly on any timeout or unrecognized transition. *)

type bag_layout = {
  ball_pocket_steps : int;
      (** Horizontal pocket taps from the initial Bag pocket to the Poké Balls
          pocket (positive = Right, negative = Left). *)
  ball_row : int;
      (** Presses in the X-button ball carousel (negative Left) to try first for
          the first ball thrown; the carousel is then read until it shows that
          ball ({!Ball_cursor}). *)
  heal_pocket_steps : int;
      (** Horizontal pocket taps from the initial Bag pocket to the Medicine
          pocket (positive = Right, negative = Left). *)
  heal_row : int;
      (** 0-based row of the item {!Pokemon_catch.Catch_state.Heal_active} uses
          in the Medicine pocket. Nothing reads that item back: the cursor is
          moved from the row it was left on in this battle (the Bag remembers
          it), the top at first. *)
  medicines : Medicine_pocket_rows.t;
      (** Named medicines for {!Pokemon_catch.Catch_state.Use_medicine}, their
          pocket row hints, and remaining counts (the cursor is positioned by
          reading the list via {!Medicine_cursor}). *)
  medicine_icons : (string * string) list;
      (** Each named medicine's icon template, the PNG's bytes
          ({!Bdsp_readers.Medicine_list.icon_asset}); a medicine without one is
          never used (the catch pauses). *)
  ball_icons : (string * string) list;
      (** Each ball's icon template, the PNG's bytes
          ({!Bdsp_readers.Ball_carousel.icon_asset}). A ball is thrown only once
          the carousel reads as it, so a ball without one is never thrown (the
          catch pauses, nothing thrown). *)
}
(** Bag navigation offsets for throwing balls and healing in battle. *)

type timing = {
  press_hold_ms : int;  (** Hold duration for confirm/menu taps in ms. *)
  press_cooldown_ms : int;  (** Cooldown after confirm taps in ms. *)
  nav_cooldown_ms : int;  (** Cooldown between D-pad cursor steps in ms. *)
  menu_settle_ms : int;  (** Settle wait after opening Fight/Pokémon/Bag. *)
  event_timeout_ms : int;  (** Max wait for the next battle event in ms. *)
  dialog_advance_ms : int;  (** Cooldown after advancing a battle dialog. *)
  black_hold_ms : float;
      (** Minimum black-screen duration to count as battle fade-out. *)
  status_cycle_ms : int;
      (** Sampling window in ms to catch the status pill that alternates with
          the level on the foe plate (0 disables extra wait in unit tests). *)
  hud_settle_ms : float;
      (** How long both HP bars must read the same, with the action menu up,
          before the battle state is read from them ({!Battle_menu_state.read};
          0 reads the menu's first frame, as unit tests do). *)
  end_timeout_ms : int;
      (** The most {!Battle_catch_end.finish} waits for the battle to end once
          its EXP panel, black screen or caught screen shows. *)
}
(** Button press and wait timings for BDSP battle navigation. *)

type config = {
  picture : Wire.box;  (** Game picture viewport from the daemon's [hello]. *)
  party_rows : int list;
      (** The save slots the in-battle Pokémon list shows top to bottom when the
          steps start, the one on the field first
          ({!Battle_party_cursor.lead_rows} at a battle's start). *)
  bag : bag_layout;  (** Bag pocket and item row offsets. *)
  timing : timing;  (** Press and wait timings. *)
}
(** Configuration for {!make}. *)

val default_timing : timing
(** Conservative default timings for BDSP battle menus on Switch. *)

val make :
  ?log:(string -> unit) ->
  ?initial_move_slot:int ->
  ?fallback_ball_steps:int ->
  config ->
  Pokemon_catch.Catch_runner.game_steps
(** Build BDSP {!Pokemon_catch.Catch_runner.game_steps} driven through
    {!Effects}. *)

(** BDSP battle adapter for {!Pokemon_catch.Catch_runner}.

    GamePilot's own module (not in the fork): implements
    {!Pokemon_catch.Catch_runner.game_steps} over {!Effects} using
    {!Bdsp_readers.Battle_hud}, {!Battle_foe_status} (the foe's Sleep and
    Paralysis pills both count as statused, so either status move works),
    {!Bdsp_readers.Battle_detector}, {!Bdsp_readers.Dialog_detector},
    {!Bdsp_readers.Battle_move_list} (the chosen move's PP on the move list),
    {!Ball_cursor} (the X-button ball carousel read onto the ball before each
    throw) and {!Switch.Black_screen}. The EXP panel
    ({!Bdsp_readers.Battle_exp_panel}), the caught Pokémon's screen
    ({!Bdsp_readers.Receive_pokemon_screen}) or a black screen after a ball end
    the battle: {!Battle_catch_end} presses B through what follows and reports
    {!Pokemon_catch.Catch_runner.Caught} only if the caught Pokémon's screen
    showed, {!Pokemon_catch.Catch_runner.Foe_fainted} after an EXP panel without
    it. A black screen or an EXP panel is never a catch on its own: a foe's
    Memento or Healing Wish faints it after a ball as well.

    A move whose PP reads 0, or whose A leaves the move list up for 2 s, is
    backed out of with B and reported as
    {!Pokemon_catch.Catch_runner.Move_refused}: BDSP does nothing on A for a
    move with no PP left, and waiting there only times out
    (battle-catch-testing-13, Synthesis at 0/5). When the list cannot be read,
    the move is confirmed unread, and that 2 s check still backs out.

    Safety invariant: this adapter never selects the Run button (row 3 of the
    BDSP battle menu) and pauses cleanly on any timeout or unrecognized
    transition. *)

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
      (** Where the named medicines of {!Pokemon_catch.Catch_state.Use_medicine}
          sit in the Medicine pocket, and how many there are: the one count of
          them, given to the policy at each action menu as [medicines_left]. The
          rows only say which way to look first: the cursor is moved onto a
          medicine by reading the list ({!Medicine_cursor}). *)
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

(** FireRed/LeafGreen battle adapter for {!Pokemon_catch.Catch_runner}, over
    {!Pokemon_battle.Battle.game_steps} and {!Frlg_readers.Battle_hud}, with
    ready-made catch policies. GamePilot's own module (not in the fork).

    It never runs from a battle, answers YES to "Use next POKéMON?" so it never
    flees after a faint, and pauses on a level-up, move to learn, evolution or
    timeout. A ball counts as a catch only on the nickname question
    ({!Battle_catch_end}). *)

type bag_layout = {
  ball_row : int;
      (** 0-based row of the target Poké Ball from the top of the Poké Balls
          pocket. *)
  heal_row : int option;
      (** 0-based row of the healing item in the Items pocket; [None]: no heal
          is configured, and a heal fails with nothing pressed rather than use
          the pocket's first row. *)
  revive : Battle_catch_tracker.revive_item option;
      (** The revive item for {!Pokemon_catch.Catch_state.Revive}, used on the
          fainted member's row of the battle's party list; [None]: a revive
          fails with nothing pressed. *)
}
(** Bag row offsets used when throwing a ball, healing or reviving in battle. *)

type config = {
  initial_active_slot : int;
      (** 1-based party slot sent out at the start of the battle. *)
  bag : bag_layout;  (** Bag pocket row offsets. *)
  event_timeout_ms : int;
      (** Maximum time in ms to wait for the next FRLG battle event. *)
}
(** Configuration for {!make}. *)

type phase1_slots = {
  sleeper_slot : int;
      (** 1-based party slot of the Spore user (default 1: Parasect). *)
  spore_move : int;
      (** 1-based move slot of Spore, or of another status move (the plan's
          [status_move], e.g. Stun Spore). *)
  swiper_slot : int;
      (** 1-based party slot of the False Swipe user (default 2:
          Farfetch'd/Scyther). *)
  false_swipe_move : int;  (** 1-based move slot of False Swipe. *)
  wall_slot : int option;
      (** 1-based party slot of the tank the False Swiper retreats to before
          balls ({!Catch_slots}' [wall_slot]); [None] (default): no retreat, a
          turn a sleeping foe may wake on. Not in the fork. *)
  send_in_order : int list;
      (** Ordered 1-based party slots to send in on a forced switch after a
          faint. *)
}
(** Party slot mapping for {!phase1_policy} (2-Pokémon catcher pair). *)

type phase2_slots = {
  catcher_slot : int;
      (** 1-based party slot of the single-slot Parasect (default 1). *)
  spore_move : int;
      (** 1-based move slot of Spore, or of another status move (the plan's
          [status_move], e.g. Stun Spore). *)
  false_swipe_move : int;  (** 1-based move slot of False Swipe. *)
  send_in_order : int list;
      (** Ordered 1-based party slots to send in on a forced switch after a
          faint. *)
}
(** Party slot mapping for {!phase2_policy} (single-slot Lv 100 Parasect). *)

val default_event_timeout_ms : int
(** Default timeout in ms when waiting for the next battle event (30000 ms). *)

val default_config : config
(** Default party slot, bag rows, and battle event timeout. *)

val default_phase1_slots : phase1_slots
(** Default Phase 1 layout: Slot 1 Spore (move 1) Parasect, Slot 2 False Swipe
    (move 1) Farfetch'd/Scyther, no wall, send-in order [[1; 2; 3; 4; 5]]. *)

val default_phase2_slots : phase2_slots
(** Default Phase 2 layout: Slot 1 Parasect with Spore (move 1) and False Swipe
    (move 2), send-in order [[1; 2; 3; 4]]. *)

val make :
  ?battle:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  ?catch_end:(balls_thrown:int -> Pokemon_catch.Catch_runner.event) ->
  ?log:(string -> unit) ->
  config ->
  Pokemon_catch.Catch_runner.game_steps
(** Build FRLG {!Pokemon_catch.Catch_runner.game_steps}. Defaults [battle] to
    {!Frlg_battle.Battle_steps.make}. After a ball, the battle's end or a Yes/No
    goes to [catch_end] (default {!Battle_catch_end.on_console}), which says
    whether it was a catch: never the battle's end alone. *)

val phase1_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  phase1_slots ->
  Pokemon_catch.Catch_state.policy
(** Catch policy for the Phase 1 2-Pokémon catcher pair (Spore first, False
    Swipe while asleep, optional sleeper wall, re-apply Spore on wake). *)

val phase2_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  phase2_slots ->
  Pokemon_catch.Catch_state.policy
(** Catch policy for the Phase 2 single-slot Lv 100 Parasect (Spore and False
    Swipe on the same slot with zero voluntary switches). *)

val spore_ball_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  unit ->
  Pokemon_catch.Catch_state.policy
(** Use Spore and throw balls with no damage phase or wall switch. *)

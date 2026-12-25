(** FireRed/LeafGreen catch policies for {!Pokemon_catch.Catch_runner}, run by
    {!Battle_catch_steps}: the Phase 1 catcher pair, the Phase 2 single
    Parasect, and Spore then balls. Each policy's turn cap is at least three
    turns per ball in [max_balls], so the ball budget ends a long catch.
    GamePilot's own (not in the fork). *)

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

val default_phase1_slots : phase1_slots
(** Default Phase 1 layout: Slot 1 Spore (move 1) Parasect, Slot 2 False Swipe
    (move 1) Farfetch'd/Scyther, no wall, send-in order [[1; 2; 3; 4; 5]]. *)

val default_phase2_slots : phase2_slots
(** Default Phase 2 layout: Slot 1 Parasect with Spore (move 1) and False Swipe
    (move 2), send-in order [[1; 2; 3; 4]]. *)

type bag = {
  medicines : string list;  (** HP medicines by slug, in the order tried. *)
  status_cures : string list;
      (** Cures for our member's status by slug, in the order tried. *)
  revives : string list;  (** Revives by slug, in the order tried. *)
}
(** What a Phase 1 catch may use from the battle's Bag
    ({!Pokemon_catch.Catch_state.policy}'s [medicines], [status_cures] and
    [revives]). *)

val turns_per_ball : int
(** The turns a policy's cap leaves for each ball of [max_balls]. *)

val no_bag : bag
(** No medicine, no status cure, no revive. *)

val phase1_policy :
  ?ball_name:string ->
  ?max_balls:int ->
  ?max_turns:int ->
  ?bag:bag ->
  phase1_slots ->
  Pokemon_catch.Catch_state.policy
(** Catch policy for the Phase 1 2-Pokémon catcher pair (Spore first, False
    Swipe while asleep, optional sleeper wall, re-apply Spore on wake), using
    the [bag] ({!no_bag} by default). *)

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

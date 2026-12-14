(** Game-agnostic state, policy, and command types for automated Pokémon
    catching.

    {!Catch_policy.decide} never chooses {!Run_away} or {!Use_battle_item}: a
    catch policy never flees from a target encounter. Only a caller's own
    decision does ({!Catch_runner.run}'s [decide]), as a roamer's bank runs once
    the foe is asleep. *)

(** Observed major status condition of a Pokémon on the field: the wild foe's
    ([foe_status]) or, in the same classes, our member's ([active_status]). *)
type foe_status =
  | Healthy  (** No major status condition is visible on its HUD. *)
  | Asleep  (** It is asleep. *)
  | Paralyzed  (** It is paralyzed. *)
  | Other_status
      (** Another major status (Burn, Poison, Freeze), which FRLG's reader
          cannot tell apart. On the foe, poison and burn hurt it each turn, so
          the policy does not chip it ({!Pokemon_catch.Foe_condition}). *)

val is_statused : foe_status -> bool
(** [true] when the wild foe has any non-{!Healthy} major status condition: a
    status move would fail on it (one major status at a time). *)

val default_status_tries : int
(** Default [status_tries] (2): one miss is luck, two in a row usually mean the
    move cannot affect the foe. *)

val default_heal_reserve : int
(** Default [heal_reserve] (2): heals wait in the ball phase until two party
    members are left standing. *)

type t = {
  turn : int;  (** Number of action menus answered so far in this battle. *)
  active_slot : int;  (** 1-based party slot currently on the field. *)
  active_hp_ratio : float option;
      (** Active party member's remaining HP fraction in [0.0 .. 1.0], or [None]
          when the HUD reader does not supply it (skips the survival check). *)
  foe_hp_ratio : float option;
      (** Wild foe's remaining HP fraction in [0.0 .. 1.0], or [None] when the
          HUD reader does not supply it (skips chipping). *)
  foe_status : foe_status option;
      (** Observed status of the wild foe, or [None] when the HUD reader does
          not supply it (skips status checks). *)
  active_status : foe_status option;
      (** Observed major status of our member on the field, in the same classes
          as [foe_status], or [None] when the game's steps do not read it (no
          cure is used, {!Status_cure}). *)
  balls_thrown : int;  (** Number of Poké Balls thrown so far in this battle. *)
  fainted : int list;
      (** 1-based party slots known to have fainted in this battle; the policy
          never switches to a slot listed here. *)
  setup_uses_done : int;
      (** Number of setup-move turns completed so far (e.g. Swords Dance). *)
  wall_move_heals_done : int;
      (** Number of times the wall's self-healing move (e.g. Synthesis, 5 PP)
          has been used so far; once exhausted, survival falls back to
          {!Heal_active}. *)
  status_uses_done : int;
      (** Number of times the status move (e.g. Sleep Powder, 15 PP) has been
          used so far; once exhausted, the policy stops selecting it. *)
  status_misses : int;
      (** Consecutive turns the status move left the foe with no status (a miss,
          or a foe it cannot affect); a landed turn resets it. At [status_tries]
          the policy stops selecting it. *)
  fallback_status_uses_done : int;
      (** As [status_uses_done], for [fallback_status_setter]'s move. *)
  fallback_status_misses : int;
      (** As [status_misses], for [fallback_status_setter]'s move. *)
  medicines_left : (string * int) list;
      (** How many of each HP medicine, status cure and revive the Bag holds
          now, by name, as the game's steps count them; a name not listed has
          none. *)
  moves_out : (int * int) list;
      (** [(party slot, move slot)] pairs the game would not use in this battle
          (no PP left, read when the move was chosen): the policy never picks
          one again, and falls back as it does when that role's Pokémon has
          fainted or its counted PP ran out. *)
  moves_blocked : (int * int) list;
      (** [(party slot, move slot)] pairs the game turned down for now with a
          message, back to the move menu with no turn used (Taunt; Disable and
          Torment show the same way), as {!Catch_runner} keeps them: blocked
          while that member stays on the field, which a switch clears. *)
  status_blocks : int;
      (** Times a status user's move was blocked so far in this battle; at
          {!Status_users.max_status_blocks} the status users are given up. *)
  hp_seen : (int * float) list;
      (** [(party slot, HP ratio)] each member had when last seen on the field
          at an action menu, as {!Catch_runner} keeps it; a slot not listed is
          unseen. *)
  largest_hit : (int * float) list;
      (** [(party slot, HP ratio)] the most each member lost in one turn so far
          (a faint counts the HP it had), as {!Catch_runner} keeps it; read by
          {!Member_hits}. A slot not listed took no hit yet. *)
  ko_risk_spent : float;
      (** The knock-out chances of the chips used so far in this battle, added
          up ({!Chip_choice.spent}), as {!Catch_runner} keeps it. *)
}
(** Observed battle state at an action menu. *)

val observed :
  turn:int ->
  active_slot:int ->
  active_hp_ratio:float option ->
  foe_hp_ratio:float option ->
  foe_status:foe_status option ->
  balls_thrown:int ->
  t
(** The state a game's steps read at an action menu: the counts
    {!Pokemon_catch.Catch_runner} keeps itself at zero for it to fill in, no
    fainted slots, no medicines, and our member's status unread (a game that
    reads it sets [active_status]). *)

val holds : t -> string -> bool
(** Whether [medicines_left] counts at least one of the named item. *)

val is_fainted : t -> int -> bool
(** Whether the party slot is listed in [fainted]. *)

val move_out : t -> int -> int -> bool
(** [move_out state slot move_slot]: whether the move is listed in [moves_out].
*)

val move_blocked : t -> int -> int -> bool
(** [move_blocked state slot move_slot]: whether the member on the field is
    [slot] and the move is listed in [moves_blocked]. *)

type setup_config = {
  slot : int;  (** 1-based party slot that uses the setup move. *)
  move_slot : int;
      (** 1-based move slot of the setup move (e.g. Swords Dance). *)
  uses : int;  (** Number of setup turns to execute before chipping. *)
  require_status : bool;
      (** When [true], apply status (e.g. Sleep) before setting up; with no
          status user left, setup is skipped. *)
}
(** Configuration for an optional stat-boosting setup phase during the foe's
    first sleep (e.g. 2× Swords Dance before False Swiping). *)

type role_config = {
  slot : int;  (** 1-based party slot fulfilling this role. *)
  move_slot : int;  (** 1-based move slot to use for this role. *)
  hp_floor : float;
      (** Minimum HP ratio before switching to the wall (or healing) for
          survival. *)
}
(** Configuration for a single-move support role such as a status setter. *)

type heavy_chipper_config = {
  slot : int;  (** 1-based party slot of the bruiser/tank chipper. *)
  move_slot : int;  (** 1-based move slot of its safe neutral attack. *)
  hp_floor : float;
      (** Minimum HP ratio before retreating to the wall (or healing). *)
  foe_hp_floor : float;
      (** Stop heavy-chipping once the foe's HP ratio is at or below this floor
          (e.g. [0.30] for 30%) so a critical hit cannot KO the target. *)
  require_status : bool;
      (** When [true], apply a status condition before sending in the chipper
          while a status user is left. *)
}
(** Configuration for an optional bruiser/tank that winds a healthy foe down to
    [foe_hp_floor] before handing off to {!false_swipe_config}. *)

type false_swipe_config = {
  slot : int;  (** 1-based party slot of the False Swipe user. *)
  move_slot : int;  (** 1-based move slot of False Swipe. *)
  require_status : bool;
      (** When [true], apply a status before sending in the False Swiper while a
          status user is left, and switch to a healthy wall before throwing
          balls. *)
  hp_floor : float;
      (** Minimum HP ratio before retreating to the wall (or healing). *)
}
(** Configuration for the HP-chipping False Swipe role. *)

type wall_config = {
  slot : int;  (** 1-based party slot of the defensive wall. *)
  heal_move_slot : int option;
      (** Optional 1-based move slot of a self-healing move (e.g. Recover). When
          [None], survival falls back to {!Heal_active}. *)
  hp_floor : float;  (** Minimum HP ratio before the wall heals itself. *)
}
(** Configuration for the defensive wall that absorbs hits while throwing balls.
*)

type policy = {
  status_setter : role_config option;
      (** Optional party member that applies a status condition (e.g. Sleep
          Powder or Thunder Wave). *)
  fallback_status_setter : role_config option;
      (** Optional fallback status user, tried once [status_setter] is given up
          (fainted, out of PP or out of [status_tries]), e.g. Sleep Powder after
          Thunder Wave meets a foe that turned Electric. *)
  status_tries : int option;
      (** Consecutive status turns that may leave the foe without a status
          before that status move is given up; once every configured status move
          is given up this way, the catch goes on without a status. [None] gives
          it up after {!Status_users.max_status_misses}. *)
  setup : setup_config option;
      (** Optional stat-boosting setup phase (e.g. Swords Dance) executed during
          the foe's first sleep before chipping. *)
  heavy_chipper : heavy_chipper_config option;
      (** Optional bruiser/tank that winds the foe down to [foe_hp_floor] (e.g.
          20%–30%) before handing off to [false_swiper]. Only runs before the
          first ball is thrown. *)
  false_swiper : false_swipe_config option;
      (** Optional party member that chips the foe's HP with False Swipe. *)
  wall : wall_config option;
      (** Optional defensive party member that absorbs damage during ball
          throws. When [None], survival heals the active member in place and
          ball throws happen directly. *)
  ball_name : string;  (** Name of the Poké Ball to throw. *)
  fallback_ball : (int * string) option;
      (** Optional [(turn, ball_name)] fallback switched to once [turn] is
          reached (e.g. Luxury Ball -> Dusk/Timer Ball at turn 25 to avoid
          Struggle KOs). *)
  max_balls : int;  (** Pause for user once this many balls have been thrown. *)
  foe_hp_target : float;
      (** Initial foe HP ratio threshold above which chipping runs. *)
  foe_hp_rechip : float;
      (** Higher foe HP ratio threshold used after balls have been thrown, to
          re-chip foes that heal (e.g. Aqua Ring or Rest). *)
  reapply_status : bool;
      (** When [true], re-apply status whenever the foe is observed {!Healthy}.
      *)
  max_turns : int;
      (** Pause for user once this many turns have elapsed, preventing Struggle
          or unbounded loops. *)
  send_in_order : int list;
      (** Ordered 1-based party slots to send in on a forced switch after a
          faint. *)
  heal_item : bool;
      (** Whether the Bag holds a configured heal for {!Heal_active}. [false]:
          {!Heal_active} is never chosen, and a member below its HP floor keeps
          to the other steps (FRLG names no heal row: its Items pocket's first
          row may be anything). *)
  medicines : string list;
      (** HP medicines by name in the order preferred (e.g. Full Restore, then
          Max Potion): once the active member is at half HP or below, the first
          one [medicines_left] still holds heals it, before any switch or the
          wall's heal move. [[]] keeps the move and {!Heal_active}. *)
  status_cures : string list;
      (** Status cures by name in the order preferred (e.g. Parlyz Heal, then
          Full Heal): the first held that cures our member's status
          ({!Status_cure.cures}) is used, after the limits and the survival step
          ({!Status_cure}). [[]] cures nothing. *)
  revives : string list;
      (** Revives by name in the order preferred (Max Revive, then Revive): the
          first one held brings back a fainted [wall] meant for the balls, or a
          fainted [chip_plan] member whose move is the chip wanted ({!Revive}).
          [[]] revives no one. *)
  heal_reserve : int option;
      (** Once the foe is ready for balls, no heal or survival switch while more
          members can fight than this reserve: a faint brings the next in for no
          turn, a heal costs a ball. [Some 0] never heals then; [None] always
          heals. *)
  lasting_status_move : int option;
      (** Optional move slot of [status_setter]'s lasting status move (e.g. Stun
          Spore: paralysis does not wear off), used instead of its own move once
          the status user could move only {!Member_hits.few_moves} times more.
      *)
  chip_plan : Chip_plan.t option;
      (** Optional damaging moves that chip the foe in place of [false_swiper],
          which chips only when none is safe; with a [wall], it comes in for the
          balls. [None]: today's False Swipe chip. *)
}
(** Complete catching strategy for a target encounter. *)

val default_policy : policy
(** Each field at its neutral value, for [{ default_policy with ... }]: no
    roles, chip plan or items, ["poke-ball"], 60 balls, 80 turns, foe HP target
    0.15 re-chipped above 0.35, no status reapplied, no send-in order. *)

(** Action chosen at a battle action menu. *)
type command =
  | Use_move of int  (** Use the 1-based move slot of the active member. *)
  | Switch_to of int  (** Switch to the 1-based party slot. *)
  | Throw_ball of string  (** Throw the named Poké Ball from the Bag. *)
  | Heal_active  (** Use a healing item on the active party member. *)
  | Use_medicine of string
      (** Use the named medicine from the Bag on the active member. *)
  | Revive of { item : string; slot : int }
      (** Use the named revive from the Bag on the fainted party [slot]: one
          turn, the member stays off the field. *)
  | Use_battle_item of string
      (** Use the named battle item (an X item) from the Bag on the member on
          the field: one turn, no party list. Never chosen by
          {!Catch_policy.decide}, only by a caller's own [decide]. *)
  | Run_away
      (** RUN from the battle: never chosen by {!Catch_policy.decide}, only by a
          caller's own [decide] ({!Catch_runner.run}). *)
  | Pause_for_user of string
      (** Stop automation safely and hand control back to the player: only at
          [max_turns] or [max_balls]. *)

val describe_command : command -> string
(** Short human-readable description of a {!command} for logs. *)

val standing_after : command -> int list -> int list
(** The fainted slots after a command carried out: a {!Revive}d slot leaves
    them. *)

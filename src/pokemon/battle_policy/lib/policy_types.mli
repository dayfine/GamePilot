(** Shared types, threat decoding, and stat-stage helpers for {!Turn_policy}.
    Ported from the fork's [PokemonFRLG_AutoStoryBattlePolicyData.h] and
    [PokemonFRLG_AutoStoryBattlePolicy.cpp]. *)

(** Lead's active status condition in battle. *)
type status =
  | Healthy  (** No status condition. *)
  | Asleep  (** SLP. *)
  | Paralyzed  (** PAR. *)
  | Poisoned  (** PSN / TOX. *)
  | Burned  (** BRN. *)
  | Poisoned_or_burned
      (** A reader that cannot tell which: only a cure for every status is sure
          to work. *)
  | Frozen  (** FRZ. *)

type foe_threat = {
  speed : int;
  likely : float;
  mean : float;
  max_hit : float;
  normal_max : float;
  lowers_accuracy : bool;
  explodes : bool;
  phazes : bool;
  charges : bool;
}
(** One foe's threat row from a plan's [foe_threats]. *)

type setup_goals = private {
  spa : int;
  accuracy : int;
  outspeed : bool;
  guard_accuracy : bool;
  torrent_power : bool;
  target_torrent : bool;
}
(** Target stat stages and Guard Spec / Torrent flags for a battle. *)

val make_setup_goals :
  ?spa:int ->
  ?accuracy:int ->
  ?outspeed:bool ->
  ?guard_accuracy:bool ->
  ?torrent_power:bool ->
  ?target_torrent:bool ->
  unit ->
  setup_goals
(** Builds {!setup_goals}, defaulting omitted stages to [0] and flags to
    [false]. *)

type policy = {
  goals : setup_goals;
  foes : foe_threat list;
  badge_speed_mult : float;
}
(** Static configuration of a budgeted-setup battle. *)

type view = {
  hp : float;
  max_hp : float;
  status : status;
  lead_speed : int;
  foe_index : int;
  foe_name : string;
  foe_fill : float;
  foe_charging : bool;
  sun_turns : int;
  surf_empty : bool;
}
(** Observable state of the current battle turn. *)

type state = {
  spa : int;
  speed : int;
  accuracy : int;
  foe_evasion : int;
  mist_turns : int;
  medicine_streak : int;
  streak_foe : int;
  streak_fill : float;
  last_medicine : string option;
  budget : Fight_budget.t option;
}
(** Mutable-across-turns stage, Mist, streak, and budget state. *)

(** Turn decision produced by {!Turn_policy.choose}. *)
type decision =
  | Use_item of { item : string; party_member : bool; why : string }
      (** Use [item] from the Bag (selecting slot 1 when [party_member]). *)
  | Attack of { why : string }
      (** Attack with the best move for the current foe. *)

type danger = { mean : float; normal_max : float }
(** Effective foe hit danger on this turn (including 1/8 poison residual). *)

val max_stage : int
(** Maximum stat stage (+6). *)

val medicines : (string * float) list
(** HP medicines ordered smallest-first: [potion], [super-potion],
    [hyper-potion], [max-potion], [full-restore]. *)

val foe_threat_of_ints : int list -> foe_threat option
(** Decodes a 7-, 8-, or 9-column [foe_threats] row. *)

val foe_of : policy -> view -> foe_threat option
(** Active foe's threat row, if [foe_index] is in range. *)

val danger_of : policy -> view -> danger
(** Active foe's effective [mean] and [normal_max] hit on this turn. *)

val own_speed : policy -> state -> view -> int
(** Lead's effective Speed after badge boost and Speed stage. *)

val outsped : policy -> state -> view -> bool
(** [true] when {!own_speed} strictly exceeds every remaining foe's Speed. *)

val spa_goal : policy -> view -> int
(** Effective Sp. Atk stage target (accounting for [torrent_power] /
    [target_torrent]). *)

val accuracy_goal : policy -> state -> int
(** Effective Accuracy stage target (accounting for [foe_evasion]). *)

val cure_of : status -> string option
(** Status's dedicated cure item slug, or [None] for {!Healthy} and for
    {!Poisoned_or_burned}, which no single status's cure is sure to heal. *)

val status_name : status -> string
(** Short display label for logs. *)

val start : ?budget:Fight_budget.t -> unit -> state
(** Fresh state at the start of a battle. *)

val item_used : state -> view -> string -> state
(** Updates stages, Mist turns, medicine streak and budget after using [item].
*)

val attacked : state -> state
(** Resets the medicine-streak counter after an attack. *)

val state_line : state -> view -> decision -> string
(** Compact one-line summary of the policy state and decision for logs. *)

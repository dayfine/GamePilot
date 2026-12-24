(** AutoStory's ["setup_battle"] action: fights a trainer battle using the
    fork's [goal-based-setup] policy (status cures, HP recovery with heal-loop
    guard, then X-item setup towards the step's stage goals before attacking).
    Ported from Programs/AutoStory/PokemonFRLG_AutoStoryBattlePolicy*. *)

open Battle_policy

type game_steps = {
  read_view :
    surf_empty:bool ->
    last_hp_ratio:float ->
    last_foe_index:int ->
    float * int * Turn_policy.view;
      (** The lead's HP ratio, the foe's place in the trainer's list, and what
          the policy decides on. *)
  use_bag_item : needs_party:bool -> string -> bool;
      (** Uses this item from the battle bag; [false] when it is not there. *)
}
(** What the setup policy reads and does at an action menu. *)

type runtime
(** What the policy keeps during one battle: boosts, Guard Spec turns, the items
    not yet found missing, and whether this menu is already counted. *)

val new_runtime : ?budget:Fight_budget.t -> unit -> runtime
(** At the start of a battle. *)

val item_due :
  log:(string -> unit) -> Turn_policy.policy -> game_steps -> runtime -> bool
(** Whether the policy wants an item at this menu. Right after a {!use_due_item}
    that failed it is asked at the same menu, which takes no second turn off the
    Guard Spec count. *)

val use_due_item :
  log:(string -> unit) -> Turn_policy.policy -> game_steps -> runtime -> bool
(** Uses the item {!item_due} asked for, or the policy's next choice when that
    one is missing; [false] when the policy ends on an attack. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs a trainer battle with the setup policy configured in [args]. *)

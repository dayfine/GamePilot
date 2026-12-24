(** The ["grind"] game action: level a party member with a {!Grind_plan} until
    it reaches the goal's level. Ported from the fork's grind step
    (Programs/AutoStory/PokemonFRLG_AutoStoryGrind.cpp and
    PokemonFRLG_AutoStoryGrindRun.h, [frlg/lean]). Unlike the C++, it passes at
    once when the member knows the goal's move, paces one step and back for a
    battle ({!Pacing}; no facing reader), and heals every [heal_every] battles
    (no HP or PP reader). A failed step raises {!Menu_input.Action_failed}. *)

type game_steps = {
  slot_of : string -> int option;  (** the species' party slot, from 1 *)
  known_moves : slot:int -> string list;  (** read on the summary *)
  level : slot:int -> int option;
      (** read on the summary; [None] when it did not read *)
  swap : int -> int -> unit;  (** two party slots trade places *)
  go_to : Pokemon_engine.Pose.grid -> unit;  (** walked to *)
  heal : Grind_plan.heal -> unit;  (** healed, then still at the heal place *)
  find_battle : unit -> unit;  (** paced until a wild battle starts *)
  battle :
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome;
  log : string -> unit;
}

val run :
  ?cap:int ->
  powers:Frlg_battle.Move_powers.t ->
  game_steps ->
  Grind_plan.t ->
  unit
(** Battles until the member reaches the target level, or one round
    ({!Grind_plan.t.round}), with the sweeper's {!Grind_plan.sweeper_moves}.
    Fails as [not_in_party], [grind_no_sweeper_move], [grind_level_unread],
    [grind_battle_failed], [grind_out_of_battles] or [grind_move_missed]. *)

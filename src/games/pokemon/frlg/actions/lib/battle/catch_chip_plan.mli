(** A catch's chip plan from Gen 3 damage ({!Frlg_battle.Move_damage}): the
    chipper's damaging moves against a foe whose stats the RNG target gives,
    each as the least and the most of the foe's HP it can take and every roll's
    damage with its chance ({!Pokemon_catch.Chip_plan.move}), and the foe HP to
    chip to: the highest that already gives the catch rate's best odds
    ({!Frlg_battle.Catch_odds.best_hp_ratio}), less one HP bar segment.
    GamePilot's own: the fork has no catch policy. *)

type chipper = {
  slot : int;  (** 1-based party slot (the plan's wall). *)
  species : string;  (** Its slug, for its base stats and types. *)
  level : int;
  moves : string list;  (** Its moves' slugs in move-slot order. *)
  attack : int option;
      (** Its Attack off the summary; [None]: anything a member of its species
          and level can have (0 to 31 IVs, 0 to 255 EVs, any nature). *)
  sp_attack : int option;  (** Its Sp. Atk, as [attack]. *)
  ko_risk : float;
      (** A risky chip's highest knock-out chance, 0 to 1
          ({!Pokemon_catch.Chip_plan.t}). *)
  ko_budget : float;  (** The battle's risky chips' knock-out chances, summed. *)
}
(** The member that chips, as the plan names it. *)

type foe = {
  species : string;
  level : int;
  nature : int;  (** 0 (Hardy) to 24 (Quirky). *)
  ivs : Frlg_rng.Pokemon_generation.ivs;
}
(** The foe as the RNG target generates it. *)

type tables = {
  base_stats : Frlg_rng.Base_stats.t;
  species : Frlg_battle.Species_battle.t;
  moves : Frlg_battle.Move_powers.t;
}
(** The game data the plan is worked out from. *)

val default_ko_risk : float
(** 0.05: below a critical hit's 1 in 16, so a move whose every critical hit
    knocks out is never risked. *)

val default_ko_budget : float
(** 0.03: risky chips stop once a battle's add up to 3% (a foe that Recovers
    would otherwise face one each cycle). *)

val hp_bar_segments : int
(** 12: the foe HP bar's segments read ({!Frlg_readers.Battle_hud}). *)

val chip_effects : string list
(** The move effects a chip may have: one hit of fixed power that leaves the foe
    no status hurting it each turn, nor confused. Fixed-damage moves (Night
    Shade, Seismic Toss, Sonic Boom, Dragon Rage) chip too, as one damage. *)

val plan :
  tables ->
  ball:string ->
  chipper ->
  foe ->
  (Pokemon_catch.Chip_plan.t * float, string) result
(** The chip plan (status first) and the foe HP ratio to chip to, as read: the
    best-odds ratio less one segment, rounded down to a segment, at least one.
    [Error] for a species, move or ball the tables do not know. *)

val load_tables : unit -> (tables, string) result
(** The tables from the repo's assets. *)

val apply :
  log:(string -> unit) ->
  ball:string ->
  chipper ->
  foe ->
  Pokemon_catch.Catch_state.policy ->
  Pokemon_catch.Catch_state.policy
(** The policy with the chip plan, its HP target (first and after balls) and the
    chipper as its wall; unchanged, with a log line, when the plan cannot be
    worked out. *)

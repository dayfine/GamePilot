(** The Gen 3 type chart, as pret pokefirered's [gTypeEffectiveness]
    (src/battle_main.c) lists it, in its order: a move's damage is scaled by
    each matching entry in turn ([Cmd_typecalc]), so rounding follows that
    order. Normal and Fighting on Ghost count (no Foresight). Types are
    lowercase names (["fire"]). GamePilot's own: the fork has no type chart.
    Pure. *)

(** How one entry scales damage. *)
type matchup =
  | Immune  (** ×0. *)
  | Half  (** ×5/10. *)
  | Double  (** ×20/10. *)

val tenths : matchup -> int
(** The entry's multiplier ×10: 0, 5 or 20. *)

val matchups : move_type:string -> defender:string list -> matchup list
(** The entries a move of [move_type] meets on a defender of these types (one or
    two; a repeated type counts once), in the table's order. *)

val multiplier : move_type:string -> defender:string list -> float
(** Combined attacking-vs-defending multiplier ([0.0], [0.25], [0.5], [1.0],
    [2.0], [4.0]) across the defender's types. *)

val is_physical : string -> bool
(** Physical in Gen 3: Normal, Fighting, Flying, Poison, Ground, Rock, Bug,
    Ghost, Steel ([IS_TYPE_PHYSICAL]); the others are special. *)

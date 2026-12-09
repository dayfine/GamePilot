(** Which of a battle's healing rules ({!Heal_rule}) heals at an action menu,
    and its item by then: a row, or a kind the game finds in its bag. Pure: the
    game's battle reads the battler's status and HP bar, asks {!pick}, uses
    {!item} and reports back with {!used} or {!drop}. Rules are kept in plan
    order; a rule whose item could not be used drops only itself. *)

type t
(** The rules and how often each has healed in this battle. *)

val make : Heal_rule.t list -> t
(** No heals yet. *)

val total_uses : t -> int
(** Every rule's [max_uses] added: the most heals the battle makes. *)

val reads_status : Heal_rule.t list -> bool
(** Some rule heals on [Poisoned]: the battler's status must be read. *)

val reads_hp : Heal_rule.t list -> bool
(** Some rule heals on [Hp_yellow]: the HP bar's colour must be read. *)

val reads_hp_fraction : Heal_rule.t list -> bool
(** Some rule has an [hp_below] limit: the whole HP bar must be read. *)

val pick : ?hp_fraction:float -> t -> poisoned:bool -> hp_low:bool -> int option
(** The first rule, in plan order, not dropped, whose trigger holds and that has
    uses left (its index), or [None]. [hp_low]: the bar is not green. A rule
    with an [hp_below] limit holds only while [hp_fraction] (the bar lit, 0 to
    1) is under it; with no [hp_fraction] it waits. *)

val item : t -> int -> Heal_rule.item
(** Rule [i]'s item now. A [Row]: its plan row, less one for each row above it
    whose item has run out (as many used, by the [Row] rules on it, as its
    [stock]). A [Kind] as the plan gives it. *)

val used : t -> int -> t
(** Rule [i] has healed once more. *)

val drop : t -> int -> t
(** Rule [i] heals no more in this battle (its item could not be used); the
    other rules, and every row, stay as they were. *)

val describe : t -> int -> string
(** Rule [i] for the log: ["row 2 when poisoned x2 (1 used)"]. *)

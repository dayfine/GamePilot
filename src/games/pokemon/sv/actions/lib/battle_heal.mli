(** Which of a trainer battle's healing rules ({!Sv_rules.Heal_rule}) heals at
    an action menu, and the row its item sits on by then. GamePilot's own: the
    fork's battles never heal. Pure: {!Trainer_battle} reads the lead's poison
    badge and HP bar and uses the item. *)

type t
(** The rules and how often each has healed in this battle. *)

val make : Sv_rules.Heal_rule.t list -> t
(** No heals yet. *)

val total_uses : t -> int
(** Every rule's [max_uses] added: the most heals the battle makes. *)

val reads_status : Sv_rules.Heal_rule.t list -> bool
(** Some rule heals on [Poisoned]: the poison badge must be read. *)

val reads_hp : Sv_rules.Heal_rule.t list -> bool
(** Some rule heals on [Hp_yellow]: the HP bar must be read. *)

val reads_hp_fraction : Sv_rules.Heal_rule.t list -> bool
(** Some rule has an [hp_below] limit: the whole HP bar must be read. *)

val pick : ?hp_fraction:float -> t -> poisoned:bool -> hp_low:bool -> int option
(** The first rule, in plan order, not dropped, whose trigger holds and that has
    uses left (its index), or [None]. A rule with an [hp_below] limit holds only
    while [hp_fraction] (the bar lit, 0 to 1) is under it; with no [hp_fraction]
    it waits. *)

val row : t -> int -> int
(** Rule [i]'s item row now: its plan row, less one for each row above it whose
    item has run out (as many used as its [stock]). *)

val used : t -> int -> t
(** Rule [i] has healed once more. *)

val drop : t -> int -> t
(** Rule [i] heals no more in this battle (its item could not be used); the
    other rules, and every row, stay as they were. *)

val describe : t -> int -> string
(** Rule [i] for the log: ["row 2 when poisoned x2 (1 used)"]. *)

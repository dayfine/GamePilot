(** Which Bag row a healing rule of a kind ({!Heal_policy.Heal_rule.item_kind})
    uses in SV: the items the Bag's icons were read as
    ({!Sv_readers.Battle_bag_icons}), the kind's best first. GamePilot's own:
    the fork's SV battles never use an item. *)

val preference :
  Heal_policy.Heal_rule.item_kind -> Sv_readers.Battle_bag_icons.item list
(** The items of the kind, the best first: [Hp_restore], Super Potion (60 HP)
    then Potion (20 HP); [Poison_cure], Antidote (cures poison only, the
    cheaper) then Full Heal, kept for the other conditions it cures. *)

val row_for :
  Heal_policy.Heal_rule.item_kind ->
  (int * Sv_readers.Battle_bag_icons.item) list ->
  (int * Sv_readers.Battle_bag_icons.item) option
(** The row (and its item) of the kind's best item among the rows read, the
    topmost when two rows hold it; [None] when no row holds one. *)

(** SV's item use from a battle's Bag (GamePilot's own: the fork's SV battles
    never use an item): Bag on the action menu, the item's row stepped to by the
    list's highlight ({!Sv_readers.Battle_bag}), A, the Use box read beside that
    row, Use, then the member. *)

val use_item : log:(string -> unit) -> unit Pokemon_battle.Battle.item -> bool
(** Uses [item]'s Medicine row on its [on_slot] (default the lead); [true] once
    the Bag closes for the turn. Anything else backs out to the action menu and
    gives [false]. *)

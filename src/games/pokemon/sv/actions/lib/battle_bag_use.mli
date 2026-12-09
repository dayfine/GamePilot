(** SV's item use from a battle's Bag, read by {!Sv_readers.Battle_bag}.
    GamePilot's own: the fork's SV battles never use an item. *)

val use_item : log:(string -> unit) -> unit Pokemon_battle.Battle.item -> bool
(** Uses [item]'s Medicine row on its [on_slot] (default the lead); [true] once
    the Bag closes for the turn. Anything else backs out to the action menu and
    gives [false]. *)

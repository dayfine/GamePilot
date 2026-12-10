(** Where a box census's hand goes in one box: the slots
    {!Frlg_readers.Pc_box_occupancy} reads as holding a Pokémon, in the walk's
    order, and the press that takes the hand one slot nearer the next. Pure.
    New: the fork has no census. *)

(** Where the hand is. *)
type hand =
  | Title  (** On the box title: DOWN puts it on slot 2. *)
  | Slot of int  (** On this row-major slot (0..29). *)

val targets : grid:bool list option -> hand:hand -> int list
(** The slots to visit, in the walk's order ({!Pc_box_walk.slot_position}): the
    ones [grid] reads as holding a Pokémon, and with the hand on a slot that
    slot and the one above it, whose reads the hand spoils. Every slot when
    [grid] is [None]. *)

val step : hand -> int -> Pc_deposit_steps.press * hand
(** The press from the hand toward this slot and where the hand then is: DOWN
    from the title, then along the column, then along the row. Never past the
    box's edges, so neither onto the title nor around a row. *)

val walk_index : int -> int
(** The walk's index (0..29) of a row-major slot: the inverse of
    {!Pc_box_walk.slot_position}. *)

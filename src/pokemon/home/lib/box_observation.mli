(** What a box sync saw of one HOME box it deposited ({!Box_sync}): each slot
    under one of four outcomes, for the living index's slot audit
    (docs/design/HOME-Living-Index-Sync.md, "The audit"). GamePilot's own; no
    C++ counterpart. *)

type t = {
  home_box : int;  (** The HOME box (1..300). *)
  moved : int list;  (** Went into the game's box. *)
  marked : int list;  (** Stayed in HOME: they show a no-entry badge. *)
  refused : int list;  (** Stayed in HOME: no badge, HOME refused each. *)
  empty : int list;  (** Held no Pokémon. *)
}
(** One box: every slot (1 to 30, row by row) in one list, each increasing. *)

val of_deposit : home_box:int -> Partial_box.deposit_outcome -> t
(** The box a deposit moved in part or one Pokémon at a time. *)

val of_whole_box :
  log:(string -> unit) ->
  home_box:int ->
  (Box_view.slot list, string) result ->
  t option
(** The box that moved whole, from the read of its slots before it did. A read
    that failed is logged and the box not observed: it moved all the same. *)

(** The rows of the BDSP Bag's Medicine pocket a catch heals from, kept while it
    uses them up.

    The pocket lists only the items held, so an item used up leaves it and every
    row below moves up one. The run says where each one starts and how many
    there are, and this tracker counts them down. The rows say only which way to
    look first: {!Medicine_cursor} finds the medicine on the list by its icon.
    Console A's pocket (2026-11-29): Potion, Fresh Water, Super Potion, Hyper
    Potion, Max Potion (全滿藥, row 4), Full Restore (全復藥, row 5), Revive, Max
    Revive, Moomoo Milk, the status heals and Full Heal (萬靈藥). *)

type item = {
  name : string;  (** The name the catch policy uses for it. *)
  row : int;  (** 0-based row in the Medicine pocket when the battle starts. *)
  count : int;  (** How many the Bag holds then (0: not in the pocket). *)
}
(** One medicine as the battle starts. *)

type t
(** The medicines' rows and what is left of each. *)

val empty : t
(** No medicines: {!row} is always [None]. *)

val make : item list -> (t, string) result
(** The tracker for these items, or an error for a negative count or row, or two
    held items given the same row. *)

val row : t -> string -> int option
(** The 0-based row of the named item now, or [None] when it is not tracked or
    none is left. *)

val held : t -> (string * int) list
(** Each item still held, with how many are left. *)

val use : t -> string -> t
(** [t] after one of the named item was used. *)

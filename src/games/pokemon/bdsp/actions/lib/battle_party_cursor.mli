(** Tracks BDSP in-battle party menu order and per-Pokémon Fight cursor memory.

    In BDSP the in-battle Pokémon list is in battle order, not the save's:
    switching a Pokémon in (by choice or after a faint) swaps it with the one on
    the field at row 0, and the list keeps that order until the battle ends. The
    catcher's options name party slots in save order, so every switch goes
    through this tracker. It sees only the catcher's own switches: a catcher
    started after other switches in the same battle (by hand, or by an earlier
    run) is told the list's order ({!of_rows}). Console A, 2026-11-29
    (battle-catch-testing-9): restarted after such switches, the catcher took
    row 1 for save slot 2 (Venusaur) and sent in Electrode, whose Discharge
    knocked out a shiny Latios at 1 HP.

    The Fight submenu remembers each Pokémon's last-selected move slot across
    turns, which the tracker keeps too. *)

type t
(** Mutable tracker of BDSP party visual rows and last-selected move slots. *)

val lead_rows : party_size:int -> lead:int -> int list
(** The list's rows at the start of a battle led by save slot [lead]: save
    order, with [lead] and slot 1 swapped. *)

val check_rows : int list -> (int list, string) result
(** [rows] when they hold each of the slots [1 .. List.length rows] once, else
    an error naming them. *)

val of_rows : int list -> t
(** A tracker for the list showing these save slots top to bottom (checked by
    {!check_rows}); the first is the Pokémon on the field. *)

val rows : t -> int list
(** The save slots the list shows now, top to bottom. *)

val active_slot : t -> int
(** The currently active 1-based logical party slot. *)

val swap_to : t -> int -> int
(** Records switching logical [slot] into battle, updating visual row 0 and
    returning the 0-based visual row [slot] occupied before the swap. *)

val last_move : t -> int
(** Last-used 1-based move slot for the currently active Pokémon (default 1). *)

val record_move : t -> int -> unit
(** Records that the currently active Pokémon selected 1-based [move_slot]. *)

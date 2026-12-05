(** Pokémon HOME's boxes as the dex box planner sees them: their size and grid,
    where a slot is, and what a reading of a slot found. *)

val capacity : int
(** Slots per HOME box: 30. *)

val columns : int
(** Slots per row of a HOME box: 6 (five rows). *)

val box_count : int
(** HOME boxes: 300. *)

val slot_numbers : int list
(** A box's slots, [1] to {!capacity}. *)

type place = { box : int; slot : int }
(** A slot: HOME box [box] (from 1), slot [slot] (1 to 30, row by row). *)

type pokemon = {
  national : int;  (** National Dex number. *)
  form : string;
      (** The form as written down, e.g. ["standard"], ["alolan"]. *)
  games : string list;
      (** The games HOME lets this copy enter, sorted: ["sv"], ["swsh"]. *)
}
(** One Pokémon in HOME. *)

(** What a reading of one slot found. *)
type observation =
  | Unknown
      (** Not read: its box was not scanned, or the slot is unreviewed. *)
  | Empty  (** Read, and nothing there. *)
  | Occupied of pokemon  (** Read, and this Pokémon there. *)

type observed
(** The slots read from some HOME boxes. *)

val observed : (int * observation list) list -> observed
(** The readings of each box, by box number; slot [i] is item [i - 1]. *)

val observe : observed -> place -> observation
(** What the reading found at [place]: [Unknown] when its box or slot was not
    read. *)

val show_place : place -> string
(** ["HOME box 261, slot 4"]. *)

(** The Boxes' cursor, moved by counting presses from where the Boxes open it,
    on the open box's first slot. Rows are the party (0) and the box's five (1
    to 5), six columns each. Ours, as the fork moves a box's Pokémon by its own
    cursor reader (PokemonLZA_BoxDetection.cpp's BoxDetector); the fork's
    presses are not ported. The probes must be subscribed
    ({!Mystery_gift.probes}). *)

(** What a cell read. *)
type cell =
  | Filled  (** A Pokémon is there. *)
  | Empty  (** No Pokémon is there. *)
  | Not_read of string  (** Why it was not read, or a Pokémon not carried. *)

type t
(** Where the cursor is: a row and a column. *)

val party_row : int
(** The party's row, above the box's (0). *)

val box_rows : int
(** How many rows a box has, below the party's (5). *)

val columns : int
(** How many columns the party's row and each box row have (6). *)

val of_slot : int -> int * int
(** A box slot's row and column: slot 1 is row 1, column 0, slot 7 row 2. *)

val opened : unit -> t
(** The cursor as the Boxes open: row 1, column 0. *)

val go : t -> row:int -> col:int -> unit
(** Pressed to the cell. *)

val read : t -> row:int -> col:int -> cell
(** Pressed to the cell, and the cell read. *)

val carry : t -> from:int * int -> onto:int * int -> (cell, string) result
(** The Pokémon on [from] carried to [onto] as above; then [onto] read ([Filled]
    when it arrived). [Not_read] when [from] holds none, or [onto] was not empty
    (the Pokémon put back on [from]). [Error] when [onto] was not empty and
    [from] does not read empty either: no Y, the Pokémon still in hand. *)

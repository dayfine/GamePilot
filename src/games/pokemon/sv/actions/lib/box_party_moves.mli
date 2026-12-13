(** Moving Pokémon between the party and a box row on SV's in-game box screen
    (main menu X, then Boxes), one at a time: Y picks the Pokémon up, A drops
    it. A is pressed only after a read shows the cursor carrying one, so a
    Pokémon's action menu, whose fifth row is Release, is never opened; if it
    shows anyway, B closes it and the move fails. Each run reads the party and
    the row first and again at the end, from the lead's card where no tooltip
    covers the grid. Not a port: the fork has no party-to-box routine of this
    shape (its [load_one_column_to_party] moves whole columns). *)

type place = Sv_readers.Box_screen.place
(** A party card or a box slot. *)

type view = {
  cursor : place option;  (** {!Sv_readers.Box_screen.cursor} *)
  holding : bool;  (** {!Sv_readers.Box_screen.holding} *)
  menu_open : bool;  (** {!Sv_readers.Box_screen.action_menu_open} *)
  box : int option;  (** {!Sv_readers.Box_screen.box_number} *)
  occupied : place -> bool option;  (** {!Sv_readers.Box_screen.occupied} *)
}
(** One read of the box screen. *)

type game_steps = {
  read_view : unit -> view option;
      (** The box screen's reads; [None] when it is not shown. *)
  press : Wire.button -> unit;  (** One press, its cooldown after. *)
  settle : unit -> unit;
      (** Wait for a box's page turn and its sprites before a full read. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What moving Pokémon reads and does in the game. *)

val boxes : int
(** SV's boxes: 32, R past the last coming back to the first. *)

val box_press : current:int -> target:int -> Wire.button option
(** R or L, whichever reaches [target] in fewer presses; [None] there. *)

val deposit : game_steps -> box:int -> row:int -> (int, string) result
(** Every party member but the lead moved into box [box]'s row [row], left to
    right in party order: the number moved. [Error] when the party holds the
    lead alone, the row's slots are not empty, or a move or the final check
    fails. *)

val withdraw :
  game_steps -> box:int -> row:int -> count:int -> (unit, string) result
(** The first [count] slots of box [box]'s row [row] moved onto the end of the
    party, left to right. [Error] when a slot is empty, the party has no room,
    or a move or the final check fails. *)

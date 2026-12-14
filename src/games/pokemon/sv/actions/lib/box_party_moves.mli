(** Moving Pokémon between the party and the transfer zone
    ({!Sv_rules.Transfer_zone}) on SV's in-game box screen (main menu X, then
    Boxes), one at a time: Y picks one up, A drops it. A is pressed only while a
    read shows the cursor carrying one, so a Pokémon's action menu (fifth row
    Release) never opens; if it shows anyway, B closes it and the move fails.
    The party and the zone are read first and at the end, from the lead's card.
    Not a port: the fork has no such routine (its [load_one_column_to_party]
    moves whole columns). *)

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

val deposit : game_steps -> Sv_rules.Transfer_zone.t -> (unit, string) result
(** The first [count] party members after the lead moved into the transfer
    zone's slots, left to right in party order. [Error] when the party has not
    that many after the lead, a zone slot does not read empty first, or a move
    or the final check (the party smaller by [count], the zone filled) fails. *)

val withdraw : game_steps -> Sv_rules.Transfer_zone.t -> (unit, string) result
(** The transfer zone's slots moved onto the end of the party, left to right.
    [Error] when the party has no room, a zone slot does not read filled first,
    or a move or the final check (the party larger by [count], the zone empty)
    fails. *)

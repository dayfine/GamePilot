(** The trade screen on one console: the cursor to a party slot and TRADE, the
    YES/NO prompts, a trade and its evolutions waited out, and CANCEL back to
    the chairs. GamePilot's own, with the cursor's moves from pret's trade.c. *)

val next_cursor_button :
  current:Frlg_readers.Trade_center.cursor ->
  target_slot:int ->
  Wire.button option
(** The next D-pad press from [current] toward party slot [target_slot] (1-6) on
    the player's 2-column grid, or [None] when it is there. *)

val select : Link_input.config -> int -> (unit, string) result
(** The cursor to the slot, A, then TRADE (the menu opens on SUMMARY). *)

val confirm : Link_input.config -> unit -> (unit, string) result
(** A on the next YES/NO over the trade screen, which opens on YES. *)

val wait_trade :
  Link_input.config -> allow_evolution:bool -> (bool, string) result
(** From both confirming to the trade screen's return: A through the scenes'
    text (B on an evolution when it is not allowed), NO then YES to a move to
    learn. [true] when evolution is allowed and an evolution scene showed (the
    trade scene reads as one too). *)

val exit : Link_input.config -> unit -> (unit, string) result
(** The cursor to CANCEL (right off the player's grid, then up and right through
    the partner's, whose left column loops without CANCEL), A, YES, then waits
    for the room around the chairs. *)

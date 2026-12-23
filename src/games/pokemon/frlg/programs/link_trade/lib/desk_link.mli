(** The Direct Corner to the Trade Center's chairs, on one console: talk to the
    attendant, TRADE CENTER, YES to the trade and the save, the left console
    BECOME LEADER and the right JOIN GROUP, the leader accepting, then the walk
    to a chair. GamePilot's own ({!Frlg_readers.Cable_club},
    {!Frlg_readers.Trade_center}). *)

val enter :
  Link_input.config -> role:Link_trade.role -> unit -> (unit, string) result
(** From facing the attendant to standing in the Trade Center's door, once the
    room fades in. Every YES/NO there is answered YES (the trade, the save,
    overwriting it, the leader's accept). *)

val seat_taps : Link_trade.role -> Wire.button list
(** The taps from the Trade Center's door to the role's chair: UP to the table
    (more than enough, the first ones may be dropped), one to the side, UP. *)

val seat :
  Link_input.config -> role:Link_trade.role -> unit -> (unit, string) result
(** {!seat_taps}, again for a tap that was dropped, then waits (never pressing
    B, which would cancel) for the trade screen, which opens once both players
    sit. *)

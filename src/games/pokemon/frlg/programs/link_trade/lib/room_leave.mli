(** Out of the Trade Center to the 2F, on one console. The left console's player
    walks from the west chair to the door and answers YES to "The link will be
    terminated if you leave the room"; both then read "Terminating link... You
    will be escorted out" and are walked out below the Trade Center's door (x =
    9). GamePilot's own. *)

val door_taps : Link_trade.role -> Wire.button list
(** The left console's taps from its chair to the door; none for the right,
    whose player stays seated until the link ends. *)

val leave :
  Link_input.config -> role:Link_trade.role -> unit -> (unit, string) result
(** {!door_taps}, tried again from where the player stands when the leave
    question doesn't show (a tap was dropped), then A through every prompt (UP
    first from NO) until the 2F column reads ({!Frlg_readers.Upstairs_column}).
*)

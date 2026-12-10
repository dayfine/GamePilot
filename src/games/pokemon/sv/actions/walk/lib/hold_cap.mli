(** How long a map walk's hold may go before it reads ({!Map_walk}): from an
    estimate at most {!estimate_hold_ms}, into a confirm waypoint at most
    {!Confirm_arrival.hold_ms}. A capped hold is a look ahead, not one of the
    leg's corrections. Moved from {!Map_walk}, with the confirm cap added. *)

val estimate_hold_ms : int
(** The longest hold from an estimate (3000 ms). *)

val cap_ms : confirm:bool -> reckoned:int -> int
(** The longest hold into a confirm waypoint ([confirm]) or from [reckoned]
    estimates in a row; [max_int] when neither caps it. *)

val capped : confirm:bool -> reckoned:int -> int -> bool
(** Whether a planned hold is over {!cap_ms}. *)

val hold_text : planned_ms:int -> int -> string
(** ["hold 1200 ms"], or ["hold 2000 ms of 4500 (capped: then read)"]. *)

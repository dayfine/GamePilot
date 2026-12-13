(** {!Box_sync}'s log lines and errors about a pair of boxes: HOME box
    [home_box] and the game box it syncs with; [nth] of [count] is the pair's
    place in its range. *)

val both_empty : home_box:int -> game_box:int -> string
(** The error for a pair with no Pokémon in either box. *)

val both_hold : home_box:int -> game_box:int -> string
(** The error for a pair holding Pokémon in both boxes before a deposit. *)

val already_deposited :
  home_box:int -> game_box:int -> nth:int -> count:int -> string
(** The log line for a pair a run before deposited. *)

val deposited : home_box:int -> game_box:int -> nth:int -> count:int -> string
(** The log line for a box deposited. *)

val returned : home_box:int -> game_box:int -> nth:int -> count:int -> string
(** The log line for a box returned. *)

val nothing_deposited : string -> string
(** The log line when a run before deposited every pair, ending in what the run
    does next. *)

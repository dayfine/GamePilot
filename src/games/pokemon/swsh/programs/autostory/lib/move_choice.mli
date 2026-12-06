(** Sword and Shield: pick a move by its place in the move list on a wild
    battle's first turn. The list's cursor starts on the move used last, which a
    checkpoint that starts from one save knows: 03.03's Slowpoke used Yawn
    (third of Growl, Acid, Yawn, Confusion), whose sleep turns slow its loss to
    the Onix, so it goes up two to Growl. Later turns' A keeps the cursor there.
    New code, no fork counterpart. *)

val presses : up:int -> (Wire.button * int) list
(** Fight, Up [up] times, then the move: each button with the wait after it. *)

val up_of_args : Json_field.obj -> (int, string) result
(** A [choose_move] event's [up], 0 to 3. *)

val run :
  Mash_control.game_steps -> up:int -> (unit, Engine_run.Failure.cause) result
(** Mashes to the battle menu, then {!presses}. *)

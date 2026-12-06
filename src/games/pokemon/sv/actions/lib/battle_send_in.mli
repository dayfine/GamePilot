(** SV's send-in after a faint (the forced party screen): the script's slot,
    then each other slot in turn while the game refuses a fainted one (its line
    closed with B). *)

val send_in : log:(string -> unit) -> slot:int -> bool
(** Send in a member; [false] when none could be. *)

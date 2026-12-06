(** SV's send-in after a faint (the forced party screen): in a double battle,
    straight to the member the script asks for or the first bench member with HP
    left ({!Sv_readers.Battle_party_health}, two on the field); in a single, or
    when no bar reads able, each slot in turn while the game refuses a fainted
    one (its line closed with two B). *)

val send_in : log:(string -> unit) -> double:bool -> slot:int -> bool
(** Send in a member; [false] when none could be. *)

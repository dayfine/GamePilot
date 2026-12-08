(** What is left of a Sword and Shield walk that stopped early, for the caller
    to resume after clearing a battle or sidestepping: moved unchanged out of
    {!Screen_walk}. *)

val legs :
  has_endpoint:bool ->
  Engine_rules.Stick_leg.t list ->
  completed:int ->
  elapsed_ms:int ->
  Engine_rules.Stick_leg.t list
(** The legs after [completed] whole ones and [elapsed_ms] of the next. A
    remainder under 250 ms is dropped, except on a last leg that ends on an
    endpoint, which keeps at least 250 ms to look for it. *)

val walk : Swsh_rules.walk -> completed:int -> elapsed_ms:int -> Swsh_rules.walk
(** The walk with its {!legs} left, their camera turns kept with them, no wait
    before it, and its earliest end moved up by [elapsed_ms]. *)

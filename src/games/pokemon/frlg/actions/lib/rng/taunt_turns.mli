(** When a roamer catch uses Taunt: on the turns the sleeping roamer is likely
    to wake and use Roar, which ends the battle. Pure but for its turn count.
    GamePilot's own; the odds behind the turns are in
    docs/research/frlg-roamer-catch-simulation. *)

type t
(** One battle's count of the roamer's sleeping turns. *)

val start : saved_sleep:int -> t
(** A new battle. [saved_sleep]: the sleep turns the save holds for the roamer,
    which wakes on the turn after them; 0 when it is not saved asleep. *)

val due : t -> Pokemon_catch.Catch_state.t -> bool
(** Taunt is due at this action menu: on the turn the saved sleep ends, and
    later on the third sleeping turn after each time it is put to sleep. Asked
    once or more at each menu, in order. *)

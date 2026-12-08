(** Provisional RNG state held during blink recovery until a later solve over
    more blinks confirms it, or dropped after consecutive failed solves.

    Ported from
    [PokemonBDSP/Programs/RngManipulation/PokemonBDSP_BlinkRecovery.{h,cpp}].
    Where we differ: the C++ boolean flag plus state and roll count are
    represented as an option. *)

type held = {
  state : Xorshift128.state;  (** Candidate RNG state held for confirmation. *)
  events : int;  (** Number of rolls it was solved from. *)
}
(** A candidate RNG state awaiting confirmation. *)

type t = {
  held : held option;  (** Currently held candidate state, if any. *)
  failed_solves : int;  (** Consecutive failed solves while a state is held. *)
}
(** Provisional confirmation tracker state. *)

val empty : t
(** No state held, no failed solves: where a recovery starts. *)

(** Outcome of applying one solve to the provisional tracker. *)
type step =
  | Keep_collecting  (** No state held and solve failed; keep collecting. *)
  | Provisional  (** First solved state; now held for confirmation. *)
  | Changed  (** A different solved state replaced the held one. *)
  | Dropped  (** Too many consecutive failed solves; held state dropped. *)
  | Confirmed  (** Solve repeated the held state; recovery confirmed. *)

val update :
  t ->
  Xorshift128.state option ->
  events:int ->
  confirmation_events:int ->
  t * step
(** Applies one solve over [events] rolls ([None] on failure). A repeat confirms
    the held state, a different state replaces it, and [confirmation_events]
    consecutive failures drop it so the blink window can slide past a misread.
*)

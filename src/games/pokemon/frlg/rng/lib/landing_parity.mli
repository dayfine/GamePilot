(** The parity a press sequence's misses keep landing on, on one console.

    On the Switch the in-game wait runs at two advances per frame
    ({!Rng_timings.switch}'s [ingame_advances_per_frame]), so a sequence's
    landings can keep one parity whatever the in-game or CSF offset, and a
    target of the other parity is never reached. Once {!min_misses} misses
    landed an odd number of advances off their aim, all on one parity, the
    target search keeps to that parity ({!locked}); one miss on the other parity
    proves both reachable and drops the record.

    GamePilot's own: the fork's [PokemonFRLG_RngCalibration.cpp] and
    [PokemonFRLG_WildRng.cpp] aim at the user's advance whatever its parity and
    have no parity filter. *)

(** The parity of an RNG advance. *)
type parity = Even  (** Divisible by 2. *) | Odd  (** Not divisible by 2. *)

type t = {
  parity : parity;  (** The parity every recorded miss landed on. *)
  misses : int;
      (** How many of them landed an odd number of advances off their aim. *)
}
(** One sequence's landings since the last miss on the other parity. *)

val min_misses : int
(** 2: off-parity misses it takes to lock the target search to [parity]. *)

val of_advance : int -> parity
(** The parity of an advance. *)

val observe : t option -> aimed:int -> landed:int -> t option
(** The record after a miss aimed at advance [aimed] landed on [landed]: a
    landing on the record's parity adds one when it is off the aim's parity; a
    landing on the other parity (or no record) starts a new one, [None] when
    that landing was on the aim's parity. *)

val locked : t option -> parity option
(** The parity the target search keeps to: the record's, once it has
    {!min_misses}; [None] otherwise. *)

val accepts : parity option -> int -> bool
(** Whether a target at this advance has the [locked] parity ([true] when there
    is none). *)

val to_json : t -> Yojson.Safe.t
(** [{"parity": "even" | "odd", "misses": n}]. *)

val of_json : ctx:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s object; [ctx] names it in errors. *)

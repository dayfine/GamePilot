(** The [daycare_hatch_egg] game action: below Four Island's Day Care man,
    facing him (on foot at (16, 14) facing north), reads the party, rides the
    egg hatch's laps ({!Egg_hatch_ride.ride}) until an egg hatches, rides back
    below the man ({!Daycare_collect_egg.back_to_man}) and reads the party
    again: one egg fewer, the hatched species in its slot. Args:
    [{"max_steps": 10600}], optional. Plain eggs, no RNG target: the egg RNG's
    hatch phase is [egg_rng]'s own. New: the fork hatches only within its RNG
    programs. *)

val name : string
(** ["daycare_hatch_egg"]. *)

val decode : Json_field.obj -> (int, string) result
(** The args' ["max_steps"], {!Egg_hatch_ride.default_max_steps} when left out.
*)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  ride_to_hatch : max_steps:int -> (bool, string) result;
      (** From below the man: onto the bike and round the laps until the hatch
          is mashed through ([true]) or [max_steps] are ridden ([false]); an
          error when SELECT shows a box. *)
  back_to_man : unit -> (unit, string) result;
      (** On the lap's rows, back below the man facing north, on foot. *)
}
(** Game reads and actions {!hatch} uses. *)

val hatch :
  game_steps ->
  max_steps:int ->
  (string list, Pokemon_engine.Failure.cause) result
(** [Ok] the party after, or [daycare_no_egg] (none in the party),
    [daycare_no_hatch] (none within [max_steps]), [daycare_ride_failed] or
    [daycare_not_hatched] (as many eggs read after as before). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_hatch_egg"]; [party] reads as after the hatch. *)

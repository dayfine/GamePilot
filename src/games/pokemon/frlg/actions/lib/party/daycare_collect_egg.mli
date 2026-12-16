(** The [daycare_collect_egg] game action: below Four Island's Day Care man (on
    foot at (16, 14), the man at (16, 13)), turns north and talks to him, and
    while he has no egg rides a visit on the bike ({!visit}: the egg hatch's
    laps, then back below him) and talks again, until his egg joins the party or
    [max_steps] are ridden. Each talk is the untimed pickup
    ({!Egg_presses.untimed_pickup}): with an egg his YES takes it; with none
    (his "check on" lines) the presses end in B through his lines. A party read
    after each talk tells which. Ends where it starts, the egg last in the
    party. Args: [{"max_steps": 6000}], optional.

    The man stands at (16, 13) unless an egg was already waiting when Four
    Island last loaded (pret's FourIsland_EventScript_TrySetDayCareManPos moves
    him to (16, 14) then); a plan that walks out of the house just after leaving
    the parents has him at (16, 13). New: the fork's egg pickup is timed for the
    RNG only. *)

val name : string
(** ["daycare_collect_egg"]. *)

val default_max_steps : int
(** 6000: 22 visits; at 20 % an egg cycle (two species, same OT) all of them
    miss in about 1 run in 135. *)

val decode : Json_field.obj -> (int, string) result
(** The args' ["max_steps"], {!default_max_steps} when left out. *)

val laps_per_visit : int
(** 6: with the way out and back, a visit is past one egg cycle (256 steps). *)

val back_to_man : Daycare_step_route.move list
(** On the bike on row 16 (or 15) to below the man facing north, on foot: west
    to the wall (9, 16), north to the wall (9, 14), east to the wall (18, 14),
    SELECT off the bike, west 2 tapped to (16, 14), a turn north. *)

val visit : Daycare_step_route.move list
(** From below the man: SELECT onto the bike, {!Egg_hatch_ride.man_to_lap},
    {!laps_per_visit} {!Egg_hatch_ride.lap}s, then {!back_to_man}. *)

val visit_steps : int
(** 274: the steps {!visit} counts. *)

type game_steps = {
  read_party : unit -> string list;
      (** From the overworld to the overworld: the party's species by slot. *)
  talk_to_man : unit -> unit;
      (** Below the man: a turn to him, his lines, YES to an egg, back to the
          overworld. *)
  ride_visit : unit -> (int, string) result;
      (** {!visit}: the steps ridden, or why the route broke. *)
  log : string -> unit;
}
(** Game reads and actions {!collect} uses. *)

val collect :
  game_steps ->
  max_steps:int ->
  (string list, Pokemon_engine.Failure.cause) result
(** Reads the party, then talks and reads again, riding a visit between talks:
    [Ok] the party with the egg last, or [daycare_party_full] (six members),
    [daycare_no_egg] (none once [max_steps] are ridden), [daycare_ride_failed]
    or [daycare_party_changed] (a read neither the party before nor it with an
    egg). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_collect_egg"]; [party] gains the egg. *)

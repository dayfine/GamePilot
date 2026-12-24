(** The [friendship_ride] game action: the bike ridden round Four Island's lap
    ({!Egg_hatch_ride}) for a number of steps, which raises the party's
    friendship. Starts where [daycare_hatch_egg] does, on foot below the Day
    Care man (16, 14); ends on foot too, but at the lap's east end (28, 16)
    facing east. The handler reports no pose: the plan's event names that one in
    its [declared_after]. Args: [{"steps": 10500}], required. New: the fork has
    no such ride. *)

val name : string
(** ["friendship_ride"]. *)

val decode : Json_field.obj -> (int, string) result
(** The args' ["steps"], 1 to 65535. *)

(** How the laps ended. *)
type laps_end =
  | All_ridden  (** Every lap; at its east end, on the bike. *)
  | Not_started  (** The hatch's text cannot be looked for: no leg ridden. *)
  | Egg_hatched of int
      (** A party egg hatched, its scene mashed through, within these steps. *)

type game_steps = {
  get_on_bike : unit -> (unit, string) result;
      (** SELECT; an error when it shows a box. *)
  ride_laps : steps:int -> laps_end;
      (** On the bike below the man: {!Egg_hatch_ride.legs} for [steps]. *)
  get_off_bike : unit -> (unit, string) result;
      (** At the lap's east end; an error when SELECT shows a box. *)
}
(** Game actions {!ride} uses. *)

val ride : game_steps -> steps:int -> (int, Pokemon_engine.Failure.cause) result
(** [Ok] the steps ridden, whole laps past [steps]; or [friendship_ride_failed]
    (the bike, or the laps not started), or [friendship_egg_hatched], which
    repeats: the ride ends there, so a party egg is hatched first
    ([daycare_hatch_egg]). *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** Registers ["friendship_ride"]. *)

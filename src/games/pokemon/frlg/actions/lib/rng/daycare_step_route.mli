(** The Day Care egg's step count on Four Island: from across the Day Care
    lady's counter out of the house, then on the bike round a loop below it,
    every leg but one ended by a wall, so the count needs no Max Repel. Tiles
    are pokefirered's ([FourIsland_PokemonDayCare], [FourIsland]). GamePilot's
    own: the fork's [daycare_steps] (PokemonFRLG_BlindNavigation.cpp) paces in
    the house and counts by a Max Repel's end; one used before this route shows
    where its 250 steps end ({!ride_report}). *)

open Grid_geometry

type leg = {
  direction : Direction.t;
  tiles : int;
  to_wall : bool;
      (** Held past its last tile, so a wall (or a person) ends it there. *)
}
(** A straight leg; a leg not to a wall is walked a tile at a time. *)

(** One part of the route. *)
type move =
  | Walk of leg  (** On foot, in the house. *)
  | Leave_house
      (** Down off the mat (4, 7): the warp and the door's own step out to (12,
          14) count no step. *)
  | Mount_bike  (** SELECT, the Bicycle registered. *)
  | Ride of leg  (** On the bike. *)

val house_exit : move list
(** From across the lady's counter (2, 4): south 3 to the wall (2, 7), east 2
    onto the mat, out. *)

val house_steps : int
(** 5: the steps {!house_exit} counts. *)

val door_legs : leg list
(** From below the door (12, 14) round to the loop's corner (9, 14): east 6, the
    loop's last seven legs: 53 steps. *)

val lap : leg list
(** The loop from (9, 14) back to it: east 9, south 2, east 10, south 7, west
    11, north 2, west 8, north 7: 56 steps. *)

val prep_steps : int
(** 254: one short of the egg roll at the second parent's 255th step. *)

val ride_legs : int -> (leg list, string) result
(** The legs from below the door that take exactly that many steps:
    {!door_legs}, then {!lap} round and round, ending at a leg's end. An error
    when no leg ends there. *)

val route : steps:int -> (move list, string) result
(** From across the counter: {!house_exit}, the bike, and {!ride_legs} for the
    rest of [steps]. 254 ends at (28, 23) facing south. *)

val route_on : from:int -> steps:int -> (move list, string) result
(** On the bike where {!route} for [from] steps ends: the rides on to [steps] in
    all. From 254 to 2578: west 11 (the 255th step), the lap's end and 41 laps,
    ten rolls, back at (9, 14). *)

val steps : move list -> int
(** The steps the moves count (the game's, as the Day Care counts them). *)

val ends_at : int * int -> leg list -> int * int
(** Where the legs, from a tile, leave the player. *)

val roll_leg : leg
(** West 11 from the route's end (28, 23) to the Pokemon Center's wall (17, 23):
    its first step is the 255th, the egg roll. *)

val after_roll : Wire.command list
(** {!roll_leg} held to its wall on the bike: after the timed step, it leaves
    the player at (17, 23) facing west however far that step went. *)

type ride_report = {
  steps_before : int;  (** Steps counted before the leg. *)
  leg : leg;
  tiles_in : int;  (** The tiles into the leg its timing guesses. *)
}
(** Where a watched box (a Max Repel's end) showed. *)

type game_steps = {
  walk : leg -> unit;
  leave_house : unit -> bool;
      (** [false] when the door's fade never starts: the player is not on the
          mat. *)
  mount_bike : unit -> bool;  (** [false] when SELECT shows a box. *)
  ride : leg -> int option;
      (** [Some tiles] when a box showed during it, cleared, and the leg held to
          its wall again; [tiles] guesses how far in it showed. *)
  log : string -> unit;
}
(** What {!walk_route} reads and does in the game. *)

val walk_route : game_steps -> move list -> (ride_report list, string) result
(** Each move in order, logged; the rides a box showed on (the Pokemon Center's
    sign after each north 2, a Max Repel's end). An error, the count being
    wrong, when no door fade follows the taps onto the mat or SELECT does not
    mount the bike. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** The D-pad held for each leg (a wall leg past its last tile, a leg not to a
    wall a tap a tile), Down off the mat with the door's fade watched, SELECT;
    each ride raced against a box, which B clears. *)

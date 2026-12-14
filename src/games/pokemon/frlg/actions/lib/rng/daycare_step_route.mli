(** The Day Care egg's step count on Four Island, every leg but the taps ended
    by a wall, so the count needs no Max Repel: the prep's 254 steps inside the
    house ({!house_route}), and other counts on the bike round a loop below it
    ({!route}). Tiles are pokefirered's ([FourIsland_PokemonDayCare],
    [FourIsland]). GamePilot's own: the fork's [daycare_steps]
    (PokemonFRLG_RngNavigation.cpp) paces in the house and counts by a Max
    Repel's end; one used before {!route} shows where its 250 steps end. *)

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
  | Walk of leg  (** On foot, in the house: a turn first. *)
  | Tap_ahead of leg  (** On foot, already facing the leg's way: no turn. *)
  | Leave_house
      (** Down off the mat (4, 7): the warp and the door's own step out to (12,
          14) count no step. *)
  | Reenter_house
      (** Up held below the door (12, 14): the turn, and the door takes the
          player back onto the mat (4, 7) facing north. No step. *)
  | Mount_bike  (** SELECT, the Bicycle registered. *)
  | Ride of leg  (** On the bike. *)

val house_exit : move list
(** From across the lady's counter (2, 4): south 3 to the wall (2, 7), east 2
    onto the mat, out. *)

val house_steps : int
(** 5: the steps {!house_exit} counts. *)

val door_leg : leg
(** East 6 from below the door (12, 14) to the lap's start (18, 14). *)

val lap : leg list
(** From (18, 14) back to it: south 2, east 10, south 7, east 2, north 1, west
    21, north 8, east 9: 60 steps. *)

val filler : leg list
(** East 22 and west 22 from (9, 22), after a lap's west 21: 44 steps that pad a
    count no lap's leg ends on. *)

val prep_steps : int
(** 254: one short of the egg roll at the second parent's 255th step. *)

val house_loops : int
(** 12: the east 10, west 10 crossings of the house's row 7. *)

val house_route : move list
(** The user's prep in the house from across the counter (2, 4), wall legs and
    {!house_loops} crossings, out of the door and back in, a tap north: 254
    steps, at (4, 6) facing north, one Down from the egg roll. *)

val ride_legs : int -> (leg list, string) result
(** The legs from below the door that take exactly that many steps: {!door_leg},
    then {!lap} round and round, with the fewest {!filler}s after the last west
    21. An error when none fits. *)

val route : steps:int -> (move list, string) result
(** From across the counter: {!house_exit}, the bike, and {!ride_legs} for the
    rest of [steps]. 254: the door leg, 2 laps, a lap with a filler, then south
    2, east 10, south 7 to (28, 23) facing south. *)

val route_on : steps:int -> (move list, string) result
(** On the bike at the end of {!route} for {!prep_steps}: the rides on to
    [steps] in all. 2575: east 2 (the 255th step), the lap's rest and 38 laps,
    ten rolls, at (18, 14). *)

val steps : move list -> int
(** The steps the moves count (the game's, as the Day Care counts them). *)

val ends_at : int * int -> leg list -> int * int
(** Where the legs, from a tile, leave the player. *)

val roll_leg : leg
(** East 2 from the route's end (28, 23) to the mailbox (31, 23): its first step
    is the 255th, the egg roll. *)

type ride_report = {
  steps_before : int;  (** Steps counted before the leg. *)
  leg : leg;
  tiles_in : int;  (** The tiles into the leg its timing guesses. *)
}
(** Where a watched box (a Max Repel's end) showed. *)

type game_steps = {
  walk : leg -> int option;
      (** As [ride], on foot; a leg not to a wall is tapped, unraced. *)
  tap_ahead : leg -> unit;
  leave_house : unit -> bool;
      (** [false] when the door's fade never starts: the player is not on the
          mat. *)
  reenter_house : unit -> bool;
      (** [false] when the door's fade never starts: not below the door. *)
  mount_bike : unit -> bool;  (** [false] when SELECT shows a box. *)
  ride : leg -> int option;
      (** [Some tiles] when a box showed during it, cleared, and the leg held to
          its wall again; [tiles] guesses how far in it showed. *)
  log : string -> unit;
}
(** What {!walk_route} reads and does in the game. *)

val walk_route : game_steps -> move list -> (ride_report list, string) result
(** Each move in order, logged; the wall legs a box showed on (a Max Repel's
    end, a sign bumped). An error, the count being wrong, when no door fade
    comes out of or back into the house, or SELECT does not mount the bike. *)

(** The live presses of {!Daycare_step_route}: each wall leg held past its last
    tile and raced against a box, which B clears; a leg not to a wall tapped a
    tile at a time; the door's fade watched out of and back into the house;
    SELECT for the bike. On foot a wall leg overshoots its last tile by 250 ms
    only, the time it spends bumping the wall. *)

val ride_hold : Daycare_step_route.leg -> Wire.command list
(** The leg held on the bike past its last tile, to its wall. *)

val ride_hold_back_to_back : Daycare_step_route.leg -> Wire.command list
(** {!ride_hold} without the release after it: the next leg's direction is
    pressed at once (the hatch lap, whose legs reverse at walls). *)

val live_game_steps : log:(string -> unit) -> Daycare_step_route.game_steps
(** The live steps. *)

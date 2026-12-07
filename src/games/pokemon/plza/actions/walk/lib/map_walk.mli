(** Walks by the full map's pin, and Wild Zone 1's way out. Ported from
    PokemonLZA_AutoStoryWorldWalks.cpp (the pin read on the map and the walk
    along map legs) and PokemonLZA_AutoStoryConsoleActions.cpp (the plan's
    [run_out_of_zone_1], with its [check_out_of_zone_1] from
    PokemonLZA_AutoStoryZone1.cpp).

    Where it differs: the fork keeps the pin its start check read and hands it
    to the checkpoint's first map read, which skips opening the map; here every
    read opens the map. *)

val read_pin : Walk.game_steps -> Map_leg.point option
(** + ([Plus]; 100 ms, then 1.5 s for the map to open), up to 8 looks 250 ms
      apart for the pin ({!Walk_screen.t.map_pin}), then B (100 ms, then 1 s for
      it to close). *)

val walk_legs :
  Walk.game_steps ->
  Map_leg.waypoint list ->
  (unit, Engine_run.Failure.cause) result
(** Each waypoint in turn by {!Map_leg}, from one pin read: face the heading
    ({!Face_heading}), walk the hold, read the pin again. [map_pin_not_read]
    when no pin reads even after a short step; [leg_off_target] when still off
    after two corrections. *)

val run_out_of_zone_one :
  Walk.game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** Up to 3 runs, each planned on one pin read ({!Wild_zone_one.exit_legs}) and
    ending in a run to the gate's A prompt ({!Gate_run}); a wild battle does not
    stop it, as leaving the zone ends it. [map_pin_not_read] with no pin;
    [gate_not_reached] with no prompt after 3 runs. *)

val check_out_of_zone_one :
  Walk.game_steps -> (unit, Engine_run.Failure.cause) result
(** {!Wild_zone_one.check_out} on map reads, logged. *)

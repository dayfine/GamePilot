(** The roaming RNG's hunt: reset and search until the roamer's intro reads
    shiny ({!Shiny_park}, each visual miss caught for calibration), then leave
    that battle without a ball, so the run saves with the shiny roamer still
    roaming. Gen 3 keeps a roamer's personality value, IVs, HP and status in the
    save, so a later catch meets the same shiny. Not in the fork, whose
    RoamingLegendaryRng catches the roamer at once with a Master Ball. *)

val run :
  Wild_rng.game_steps ->
  leave:(unit -> unit) ->
  attempts:int ->
  party:int ->
  (string, string) result
(** {!Shiny_park.run}, then [leave] (the flee, or the roamer's own flight on its
    first turn) once a shiny is parked; [leave] is not called when no shiny is
    found. *)

val leave_battle : log:(string -> unit) -> unit -> unit
(** The live [leave]: {!Roamer_search.flee} with the screen facts it settles on.
    RUN at the action menu; a roamer that flees first ends the battle the same
    way. Fails as [roamer_not_fled]. *)

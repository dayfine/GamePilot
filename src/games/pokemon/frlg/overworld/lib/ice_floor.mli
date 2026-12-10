(** FireRed's ice floors, in Icefall Cave. A step onto ice ([MB_ICE],
    PokemonSimulation's [i]) slides the player on the way they stepped until the
    tile ahead stops them or they step off the ice: while the player stands on
    ice the game moves them on in their moving direction before it reads the
    D-pad ([ForcedMovement_Slip] at [PlayerWalkFast], a run's tile time, in
    pokefirered src/field_player_avatar.c). Stopped on ice by a wall, they step
    off any other free way. Thin ice ([MB_THIN_ICE], [I]) cracks under a first
    step and drops the player a floor on the next
    ([IcefallCaveIcePerStepCallback], src/field_tasks.c): the walks step on each
    tile once, and the drop is its own action. GamePilot's own: the fork has no
    ice. Pure. *)

val slide_end : on_ice:('p -> bool) -> ahead:('p -> 'p option) -> 'p -> 'p
(** From the tile a step lands on: on to the tile ahead ([ahead], [None] when
    something stops the player) while the player stands on ice ([on_ice]); where
    the slide stops. *)

val press_time : running:bool -> int -> int
(** The time of a press that moves the player [tiles] tiles over ice, in tiles
    of the player's gait: the first a step at that gait, the rest slid at a
    run's time. Running, [tiles]; walking, 1 and half the rest, rounded up. *)

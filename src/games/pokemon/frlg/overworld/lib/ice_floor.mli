(** FireRed's ice floors, in Icefall Cave. A step onto ice ([i]) slides the
    player on their way until the tile ahead stops them or they step off the
    ice, at a run's tile time (pokefirered [ForcedMovement_Slip],
    src/field_player_avatar.c). Thin ice ([I]) cracks under a first step and
    drops the player a floor on the next ([IcefallCaveIcePerStepCallback],
    src/field_tasks.c): walks cross it once; the drop is its own action.
    GamePilot's own: the fork has no ice. Pure. *)

val slide_end : on_ice:('p -> bool) -> ahead:('p -> 'p option) -> 'p -> 'p
(** From the tile a step lands on: on to the tile ahead ([ahead], [None] when
    something stops the player) while the player stands on ice ([on_ice]); where
    the slide stops. *)

val press_time : running:bool -> int -> int
(** The time of a press that moves the player [tiles] tiles over ice, in tiles
    of the player's gait: the first a step at that gait, the rest slid at a
    run's time. Running, [tiles]; walking, 1 and half the rest, rounded up. *)

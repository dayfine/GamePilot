(** Reader: how wide the player's red pack stands on screen while they run away
    from the camera. The camera comes nearer as it looks up, so the pack's width
    tells its tilt. GamePilot's own; it reads {!Standout_pokemon}'s probe. *)

val width : Effects.measurements -> float option
(** Pixels of the 1920x1080 frame; none when no red stands where the player
    runs. A pack half hidden reads narrow. *)

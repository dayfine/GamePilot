(** Reader: the overworld, by the yellow ball at the bottom of the minimap's
    radar (console A, 2026-11-30, 1080p), as the fork finds the overworld
    (Inference/Overworld/PokemonSV_OverworldDetector.cpp: its ball box 0.890,
    0.800, 0.030, 0.060). On console A's frames the box (x 1709 to 1766, y 864
    to 929) is 13 to 20% yellow (red and green 160 up, blue 31 at most) in the
    overworld and 1% at most on any dialog, cutscene, menu or the map.

    Where it differs: the fork finds the ball as a waterfilled blob of that
    yellow and checks its shape; this counts the yellow. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The ball box's yellow count. *)

val shown : Effects.measurements -> bool
(** The overworld: between 5% and 35% of the box yellow (the radar ball alone is
    13 to 25% of the box, rising to ~30% when an objective marker overlaps the
    ball on the minimap; larger solid yellow patches like Pokecenter ground pads
    during cutscenes exceed 35%), and when the probe reports a mean RGB, its
    red-minus-green gap is at most 55 (yellow radar ball is ~25 to 38; orange
    scenery like Naranja Academy's Entrance Hall bench is ~87). *)

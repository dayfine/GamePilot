(** A patch of bare brown ground seen across a lawn, as where the lawn from Area
    Zero's Station 1 ends at a dip between two rocks: the largest that is at
    least 2.7 times as wide as it is high. It goes by colour in Area Zero's
    light, and a station's floor or a rock's sunlit face can have that colour:
    ask only outdoors, where one is expected. GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.find@1] from the picture's top down to the player's knees. *)

val read : Effects.measurements -> Switch.Native_box.t option
(** The box around the patch. A Pokémon or a stone before it can cut it: the box
    is then around the largest piece that is still that flat. [None] when none
    is, as with ground seen up a slope, or without the probe. *)

(** A leafy tree that stands clear of the lawn: the largest patch of leaf colour
    that neither reaches down to the player's waist, as the lawn does, nor is
    smooth like far grass or a flat strip like the lawn beyond a river, with the
    other such patches close beside it. A far tree in haze is as smooth and is
    not read, nor is a crown seen against the lawn. Grass and ivy can read as a
    tree too: ask only where one is expected. GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.find@1] over the whole picture: the patches of leaf colour, and what
    is solid in them. *)

val read : Effects.measurements -> Switch.Native_box.t option
(** The box around those patches: the crown as far as it is in the picture, less
    small loose bunches of leaves and what is beyond a close tree's wide trunk.
    A bush close beside the tree is taken for a part of it. [None] without a
    tree or without the probes. *)

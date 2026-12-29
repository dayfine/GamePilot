(** A leafy tree that stands clear of the lawn: the largest unbroken patch of
    leaf colour that neither reaches down to the player's waist, as the lawn
    does, nor is smooth like far grass. A far tree in haze is as smooth and is
    not read, nor is a crown seen against the lawn. Grass and ivy can read as a
    tree too: ask only where one is expected. GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.find@1] over the whole picture: the patches of leaf colour, and what
    is solid in them. *)

val read : Effects.measurements -> Switch.Native_box.t option
(** The box around that patch: the crown, or the largest piece of it where a
    trunk, a branch or the picture's edge cuts it. An edge of the box may then
    be the trunk, not the crown's end. [None] without a tree or without the
    probes. *)

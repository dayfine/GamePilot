(** Reader: Orthworm (the Quaking Earth Titan) in sight above the player at the
    end of its chase: a pink-red blob of its body in the middle of the screen.

    GamePilot's own: the fork has no reader for it. A [core.find@1] probe over
    the middle band, ten green-sliced ranges with red well over green (the .ml);
    the largest blob big and solid enough is Orthworm. It also sees Orthworm's
    head out of a hole: in view, not proof the chase is over. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the search box: the middle 40% across, 10% to
    46% down (above the player's head, below the banners, clear of the minimap).
*)

val read : Effects.measurements -> (float * float) option
(** The centre of Orthworm's largest body blob, in [0..1] screen fractions;
    [None] when no blob is big and solid enough or the probe is missing. *)

val shown : Effects.measurements -> bool
(** {!read} found Orthworm. *)

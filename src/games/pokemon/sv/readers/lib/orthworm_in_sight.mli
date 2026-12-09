(** Reader: Orthworm (the Quaking Earth Titan) in sight above the player at the
    end of its chase (05.17-orthworm-chase): a pink-red blob of its body in the
    middle of the screen, above the player and their ride.

    GamePilot's own: the fork has no reader for it (its Orthworm checkpoint
    plays timed moves and checks nothing). A [core.find@1] probe over the middle
    band with two pink-red colour ranges, dark and lit; the largest blob big and
    solid enough is Orthworm. Its ranges and limits (the .ml) fit Orthworm on
    the ground at the chase's end and nothing on a missed chase's end frames. It
    also sees Orthworm's head looking out of a hole: the end check proves
    Orthworm is in view, not that the chase is over. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the search box: the middle 40% across, 10% to
    46% down (above the player's head, below the banners, clear of the minimap).
*)

val read : Effects.measurements -> (float * float) option
(** The centre of Orthworm's largest body blob, in [0..1] screen fractions;
    [None] when no blob is big and solid enough or the probe is missing. *)

val shown : Effects.measurements -> bool
(** {!read} found Orthworm. *)

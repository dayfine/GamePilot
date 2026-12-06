(** Reader: whether the player rides Koraidon or Miraidon, from the main menu
    (X), as the fork reads it (Programs/AutoStory/PokemonSV_AutoStoryTools.cpp):
    the strip along the bottom of the menu's ride row, x 0.05 to 0.30 and y
    0.995 to 0.998 of the frame (x 96 to 576, y 1075 to 1078 at 1080p), is dark
    on foot and lit when riding.

    Console A, 2026-12-05, Scarlet (Traditional Chinese) and Violet (English),
    1080p (images/ride): on foot, and right after a fly, the strip reads (20,
    40, 45) with no spread in both games; riding, (255, 255, 179) and (255, 255,
    173) with stddevs summing to 8 at most. So a fly lands on foot. The strip
    reads [On_foot] when its channels sum to 250 at most, [Riding] when red and
    green are 200 up and red 40 over blue, either only with stddevs summing to
    30 at most; else nothing. With the colours shifted as another capture card
    might show them (regen_fixture.sh), on foot sums to 133 at most, riding
    keeps red and green 230 up and red 57 over blue, and the stddevs sum to 9 at
    most. The overworld with no menu open (the Blueberry bridge, pale (218, 234,
    229)) reads nothing; a dark overworld would read [On_foot], so read it only
    with the menu open.

    Where it differs: the fork's dark test
    (CommonTools/Images/SolidColorTest.cpp, channels summing to 100 at most)
    would not hold on console A's (20, 40, 45), which sums to 105; this reads
    dark up to 250 and also tells the ride's yellow from anything else. Not
    wired into the walks yet: SV AutoStory tracks how the player travels (its
    Story_checkpoint); this is for recovering from a wrong mode, wired in when a
    run first fails from one (user, 2026-12-05). *)

(** How the player travels, as the main menu's ride row shows it. *)
type t =
  | On_foot  (** The strip dark: no ride. *)
  | Riding  (** The strip the ride's yellow: on Koraidon or Miraidon. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The strip's colour. *)

val read : Effects.measurements -> t option
(** The travel the strip shows; [None] when it is neither dark nor the ride's
    yellow (no main menu). *)

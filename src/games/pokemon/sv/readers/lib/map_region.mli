(** Reader: which region's map the map app shows, right after R switches it
    (console A, Violet, English, 2026-12-05, 1080p). The switch puts the cursor
    on the region's anchor at the screen's centre, so two patches beside it, up
    and to either side (x 660 to 720 and 1140 to 1200, y 410 to 450: clear of
    the cursor's red, yellow and cyan ring and of the place's name under it),
    show the anchor's ground:
    - Paldea's Great Crater, grey diagonal hatching: every channel's mean 70 to
      150, the means within 45 of each other, stddevs summing to 45 at most;
    - Kitakami's Crystal Pool, pale cyan and white on pale tan: every channel's
      mean 140 up;
    - Blueberry's Terarium map, teal: red's mean 120 at most and blue's 50 over
      it.

    A region reads when both patches show it. On console A's frames
    (images/map-region) and on them with their colours shifted as another
    capture card might show them (regen_fixture.sh), the crater's means lie
    within 86 to 131 and 32 of each other with stddevs summing to 24 at most,
    Kitakami's least mean is 155 at least, Blueberry's red 90 at most and blue
    81 over it; Kitakami's map at Mossui Town with a fly prompt (a negative for
    each) reads as none.

    Not in the fork, whose fly (PokemonSV_WorldNavigation.cpp) stays on one map.
*)

(** A region's map. *)
type t =
  | Paldea  (** The grey crater: Paldea's map after a switch. *)
  | Kitakami  (** The pale Crystal Pool: Kitakami's map after a switch. *)
  | Blueberry  (** The teal Terarium: Blueberry's map. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two patches' colours. *)

val read : Effects.measurements -> t option
(** The region both patches show; [None] when they disagree or show none. *)

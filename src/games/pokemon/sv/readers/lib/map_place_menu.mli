(** Reader: the menu A opens on the map at the cursor, ported from
    Inference/Map/PokemonSV_MapMenuDetector.cpp (the fork's fly-menu and
    destination-menu detectors). The menu opens beside the cursor, at the
    screen's centre, as white rows: at a flypoint three ("Fly here", "Set as
    destination", "Never mind"), elsewhere two ("Set as destination" or "Clear
    destination", then "Never mind"). Three strips across the rows, as the fork
    places them (x 0.523 to 0.603 of the frame): y 0.680 (height 0.010) and
    0.744 (height 0.020) for the fly menu, y 0.670 (height 0.020) and the same
    0.744 for the other. A strip is white as the fork's white test in
    CommonTools/Images/SolidColorTest.cpp tests it with the limits the fork
    passes for the menu's slightly translucent white: channels summing to 500
    up, stddevs summing to 25 at most, shares within 0.08 of a third.

    On console A's frames (the three-row menu in English and in Traditional
    Chinese, the two-row "Clear destination" menu a wrong aim opened on
    2026-12-05, the map with no menu, the overworld and a fly prompt) and on
    them with their colours shifted as another capture card might show them (the
    readers' regen_fixture.sh), the menus' white strips sum to 653 up, with
    stddevs summing to 20 at most and shares within 0.025 of a third; the
    two-row menu's 0.744 strip, the map's, has stddevs summing to 49 up. As the
    fork notes, a white map (Kitakami's Crystal Pool) reads as a fly menu too:
    read it only once the map's own frame has gone ({!Map_screen.Not_shown}), as
    it does while a menu is open. *)

(** The menu at the map's cursor. *)
type t =
  | Fly_menu  (** "Fly here" first: the cursor is on a flypoint. *)
  | Destination_menu
      (** "Set as destination" or "Clear destination" first, with no "Fly here":
          the cursor is not on a flypoint. *)
  | No_menu  (** Neither: no menu, or another screen. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The three strips' colours. *)

val read : Effects.measurements -> t
(** {!Fly_menu} when the 0.680 and 0.744 strips are white, else
    {!Destination_menu} when the 0.670 strip is white and the 0.744 one is not,
    else {!No_menu}. *)

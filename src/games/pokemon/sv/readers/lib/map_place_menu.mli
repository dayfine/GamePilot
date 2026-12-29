(** Reader: the menu A opens at the map cursor, ported from
    Inference/Map/PokemonSV_MapMenuDetector.cpp (white-strip test from
    CommonTools/Images/SolidColorTest.cpp). The strips must be whiter than in
    the fork, which takes a river's light grey bed for a menu.

    Caller contract: read only once the map frame is gone
    ({!Map_screen.Not_shown}); bright white map terrain otherwise reads as a fly
    menu. *)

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

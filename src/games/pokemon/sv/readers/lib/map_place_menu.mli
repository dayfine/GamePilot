(** Reader: the menu A opens at the map cursor, ported from
    Inference/Map/PokemonSV_MapMenuDetector.cpp (white-strip test from
    CommonTools/Images/SolidColorTest.cpp). The fork looks at the white strips
    alone, which a white map, a river's bed or a white Pokémon passes too. Here
    the yellow bar on the menu's first row must be there as well: yellow where
    it is drawn, and not just under it. *)

(** The menu at the map's cursor. *)
type t =
  | Fly_menu  (** "Fly here" first: the cursor is on a flypoint. *)
  | Destination_menu
      (** "Set as destination" or "Clear destination" first, with no "Fly here":
          the cursor is not on a flypoint. *)
  | No_menu
      (** Neither: no menu, another screen, or the bar moved off the first row.
      *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The three white strips' colours, and the share of yellow in the bar's box
    and in the box under it. *)

val read : Effects.measurements -> t
(** {!No_menu} unless the bar is on the first row. Then {!Fly_menu} when the
    0.680 and 0.744 strips are white, {!Destination_menu} when the 0.670 strip
    is white and the 0.744 one is not, else {!No_menu}. *)

(** Reader: whether the player rides Koraidon or Miraidon, from the main menu
    (X), as the fork reads it (PokemonSV_AutoStoryTools.cpp): the strip along
    the bottom of the ride row is dark on foot and the ride's yellow when
    riding. A walk's travel change reads it before Plus (Travel_change). The
    fork's dark test (CommonTools/Images/SolidColorTest.cpp, a sum of 100)
    misses the on-foot strip's 105; this reads dark up to 148. Read it only with
    the menu open: deep shade, a black screen or, with the colours shifted, a
    menu in the map app reads on foot too. *)

(** How the player travels, as the main menu's ride row shows it. *)
type t =
  | On_foot  (** The strip dark: no ride. *)
  | Riding  (** The strip the ride's yellow: on Koraidon or Miraidon. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The strip's colour. *)

val read : Effects.measurements -> t option
(** The travel the strip shows; [None] when it is neither dark nor the ride's
    yellow (no main menu). *)

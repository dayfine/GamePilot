(** The minimap's icons (wild Pokémon, a Pokémon Center, a flypoint), found by
    the near-black outlines the map's artwork never has, so {!Minimap_position}
    can leave them out of a weak match. *)

val weak_score : float
(** A whole-ring match below this (0.5) is matched again without the icons; the
    masked match is kept only when it reaches this itself. *)

val mask : width:int -> height:int -> string -> bool array
(** [mask ~width ~height pixels]: [true] at each pixel of the 8-bit gray patch
    within 4 px (a square) of a pixel darker than 70. Below 70 are at most 0.2%
    of any reference map's pixels. *)

val masked_wins : masked_score:float -> moved:float option -> bool
(** Whether the masked match replaces the whole ring's: it reaches {!weak_score}
    and lands more than 6 px from the whole ring's ([moved]; [None] when the
    whole ring found nothing). A gross misread is fixed; a match only nudged by
    a pixel or two is not taken, so every recorded run still replays. *)

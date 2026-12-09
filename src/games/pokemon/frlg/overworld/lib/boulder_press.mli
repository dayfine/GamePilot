(** What one step tap toward a Strength boulder did, read from the game screen
    before and after it, as the fork reads it
    (Overworld/PokemonFRLG_BoulderPushReader.cpp, with the scroll test of
    Overworld/PokemonFRLG_OverworldRecoveryWalk.cpp). A push leaves the map
    still and changes only the two tiles ahead of the player; the next tap
    scrolls the map a tile. Where we differ: the daemon sends gray pixels, so
    each RMSD is scaled to the fork's colour one; its thresholds are kept. *)

type image = { width : int; height : int; pixels : string }
(** The game screen in game pixels (240 by 160), 8-bit gray, row by row. *)

type read = {
  scrolled : bool;
      (** The map scrolled: the player walked a tile ({!tap_scroll_change} over
          {!wall_tap_moved_rmsd}). *)
  boulder_moved : bool;
      (** The two tiles ahead of the player changed: a boulder left the first
          for the second, or for a hole there. Read only when the map stayed. *)
}
(** What one step tap toward a boulder showed. *)

val probes : Wire.probe_spec list
(** The whole game screen as gray pixels, every frame: subscribe it only around
    a push. *)

val screen : Effects.measurements -> image option
(** The game screen the probe read in this frame. *)

val wall_tap_moved_rmsd : float
(** 20: how much the edge quarters of the screen may change on a tap that did
    not step, as the fork judges a tap into a wall. *)

val boulder_moved_rmsd : float
(** 30: how much the two tiles ahead must change for a boulder to have moved
    (76.5 for a pushed boulder against 11.3 between two cave floor tiles, on the
    Switch). *)

val still_rmsd : float
(** 6: how much two shots of a still screen may differ. *)

val rmsd : image -> image -> x:int -> y:int -> w:int -> h:int -> float
(** The RMSD of the box (game pixels) between two shots, on the fork's colour
    scale. *)

val tap_scroll_change : image -> image -> float
(** What three of the four edge quarters of the screen (top, bottom, left,
    right, all clear of the player in the middle) changed by at least: the third
    largest {!rmsd}. Where we differ: the fork takes the largest, which a person
    turning in a corner sets off. *)

val still : image -> image -> bool
(** Two shots alike: the whole screen's {!rmsd} at most {!still_rmsd}. *)

val read : before:image -> after:image -> Grid_geometry.Direction.t -> read
(** A tap that way, read from the shots before and after it. *)

(** What one step tap toward a Strength boulder did, read from the game screen
    before and after it: the fork's [read_boulder_press]
    (Overworld/PokemonFRLG_BoulderPushReader.cpp) and the [tap_scroll_change] it
    uses (Overworld/PokemonFRLG_OverworldRecoveryWalk.cpp). A tap into a boulder
    pushes it a tile while the player walks in place (pret pokefirered
    field_player_avatar.c, [DoBoulderDust]): the map stays, and only the two
    tiles ahead of the player change. The next tap walks the player onto the
    tile the boulder left, and the map scrolls a tile.

    Where we differ: the daemon sends grayscale pixels, not colour, so each RMSD
    is taken on gray and scaled by √3 to stand for the fork's colour RMSD over
    three channels of a gray change; the fork's thresholds are kept. *)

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
(** 20: the fork's [WALL_TAP_MOVED_RMSD], how much an edge quarter of the screen
    may change on a tap that did not step. *)

val boulder_moved_rmsd : float
(** 30: the fork's [BOULDER_MOVED_RMSD] (76.5 for a boulder pushed on Victory
    Road 1F against 11.3 between two of the cave's floor tiles, console B,
    2026-11-16). *)

val still_rmsd : float
(** 6: the fork's [BOULDER_STILL_RMSD], how much two shots of a still screen may
    differ. *)

val rmsd : image -> image -> x:int -> y:int -> w:int -> h:int -> float
(** The RMSD of the box (game pixels) between two shots, on the fork's colour
    scale. *)

val tap_scroll_change : image -> image -> float
(** The largest {!rmsd} over the four edge quarters of the screen (top, bottom,
    left, right), all clear of the player in the middle. *)

val still : image -> image -> bool
(** Two shots alike: the whole screen's {!rmsd} at most {!still_rmsd}. *)

val read : before:image -> after:image -> Grid_geometry.Direction.t -> read
(** A tap that way, read from the shots before and after it. *)

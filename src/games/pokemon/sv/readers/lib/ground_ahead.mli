(** The ground ahead of the player with the camera at its top pitch (the
    map-like view, straight down on the player): how much of each cell of a grid
    ahead is not grass. A rock, a ledge's face, a cliff's drop and a wild
    Pokémon of any colour all read as not grass. GamePilot's own. *)

type t = {
  near : float array;
      (** The row just ahead, about 0.15 to 0.85 s of running: each column's
          share that is not grass, 0 to 1, left to right. *)
  far : float array;  (** The row beyond it, to about 2 s. *)
}
(** Two rows of cells ahead of the player, the nearer first. *)

val columns : int
(** How many columns a row has; the middle one is straight ahead. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.find@1] per cell. *)

val read : Effects.measurements -> t
(** The cells on a frame; a cell with no result reads 0. *)

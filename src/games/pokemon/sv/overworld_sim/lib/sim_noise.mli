(** What a real reader gets wrong, added to the simulator's clean blobs: the
    feet's row read some pixels off (a range error that grows with the square of
    the distance, as on the console), the side a little off, a Pokémon missed in
    a frame now and then, and a stray blob on the grass. *)

type t = {
  feet_px : float;  (** spread of the feet's and the top's row, pixels *)
  side_px : float;  (** spread of the box's column, pixels *)
  drop : float;  (** share of frames a seen Pokémon is missed in *)
  stray_per_frame : float;  (** chance of a stray blob in a frame *)
}
(** How noisy the reader is. *)

val quiet : t
(** No noise: the simulator's clean readings. *)

val console : t
(** About the console's: feet rows off by a few pixels, now and then ten. *)

val blob :
  Random.State.t -> t -> Wire.Blob_find.blob -> Wire.Blob_find.blob option
(** One clean blob as the noisy reader reads it; none when it is missed. *)

val normal : Random.State.t -> float -> float
(** A normal draw of this spread around 0; 0 with no draw for a spread of 0. *)

val stray : Random.State.t -> t -> Wire.Blob_find.blob option
(** A blob read on the grass where nothing stands, now and then. *)

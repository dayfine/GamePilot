(** The player's red pack among {!Standout_pokemon}'s pieces, while they run
    away from the camera. *)

type across_and_top = {
  across : float;  (** its width, pixels of the 1920x1080 frame *)
  top_row : float;  (** its highest row *)
}
(** Where the pack's pieces, taken together, are on the screen. *)

val find : Wire.Blob_find.blob list -> across_and_top option
(** None when no red stands where the player runs. A pack half hidden reads
    narrow. *)

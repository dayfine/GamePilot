(** How {!Pokemon_tracks} places sightings: how sure a place is, what the camera
    shows, and how long a track is believed and kept. *)

type camera = {
  px_range : float;  (** range squared over this: the range a pixel row spans *)
  feet_px : float;  (** the reader's error in the feet's row *)
  side_px : float;  (** and in their column *)
  focal_px : float;
  behind : float;  (** the camera's distance behind the player *)
  least_side : float;  (** a sighting's side is never better than this *)
}
(** The camera's errors, on the 1920x1080 frame. *)

type view = {
  slope : float;  (** half the view across, over the distance ahead *)
  slope_from : float;  (** measured from this far behind the player *)
  from : float;  (** the nearest it shows ahead *)
}
(** What the camera shows, less a margin for a Pokémon cut by its side. *)

type t = {
  camera : camera;
  view : view;
  confirm_over_ms : float;  (** its sightings are spread over this at least *)
  confirm_within_ms : float;
      (** one not believed yet is forgotten after so long unseen *)
  forget_in_view_ms : float;
      (** a believed one, unseen where the camera shows it *)
  forget_out_of_view_ms : float;  (** unseen beside or behind the player *)
  speed_after_ms : float;  (** seen this long before its speed counts *)
  closing_sigmas : float;  (** and sure to this, when it comes at the walk *)
  other_sigmas : float;  (** or to this, any other way *)
  new_after_ms : float;
      (** a sighting sooner than this after the last tells less: the reader is
          wrong the same way again *)
  never : float;  (** a sighting this far from a track is never it *)
  in_line : float option;
      (** a sighting left over this near the line of sight to a track not seen
          is that one, read nearer or farther *)
  or_stands : bool;
      (** a sighting where a track was seen last is that one too, whatever its
          speed read *)
}
(** One way of placing sightings. *)

val fixed : t
(** For places by {!Overworld_camera}, looked at many times a second. *)

val by_tilt : t
(** For places by {!Sv_walk_live.Tilted_camera}, for looks up to 0.4 s apart. *)

val measured_variance : camera -> float * float -> float * float
(** The variance, along and across the camera's view, of a sighting that far
    ahead of the player and to their side. *)

(** Cuts the player's open-eye template at run time from a capture of pixels
    around the eye ([core.gray_pixels@1]) containing blinks
    ({!Eye_blink_frames}), so blink readers work without a hand-cut crop.

    Picks the candidate window whose open-frame template scores highest while
    dipping cleanly on the 1.017 s blink tick ({!Eye_blink_frames.check_rolls}).
    Not a port: the fork uses hand-cut player-eye templates. *)

type cut = {
  x : int;  (** Template top-left x in the capture pixels. *)
  y : int;  (** Template top-left y in the capture pixels. *)
  template : Gray_image.t;  (** Cut open-eye grayscale template. *)
  open_score : float;
      (** The 10th percentile of its best score on open frames. *)
  closed_score : float;
      (** Highest of each blink's lowest score (the shallowest dip). *)
  rolls : float list;  (** Blink timestamps it was cut on, in seconds. *)
}
(** A template cut from a capture, where it was cut and how it scored there. *)

val min_open_score : float
(** 0.9: what {!field-open_score} must reach. *)

val min_dip : float
(** 0.15: how far below the open frames' median a blink must dip, as a fraction
    of that median. *)

val sizes : (int * int) list
(** The template sizes tried, [(w, h)] in game pixels: the eye opening alone at
    1080p, and taller ones that take in the brow. *)

val cut : Eye_change_maps.t -> (cut, string) result
(** The template the capture's blinks pick; [Error] saying why when they hold
    fewer than two rolls or no window passes. *)

val cut_blinks :
  Eye_change_maps.t -> Eye_blink_frames.found -> (cut, string) result
(** {!cut} on blinks found elsewhere ({!Eye_blink_sites}, which tells the eye
    from other places that change in a large capture), not found again in these
    frames, which must be the ones they were found in. *)

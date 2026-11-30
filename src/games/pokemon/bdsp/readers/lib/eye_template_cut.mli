(** Cuts the player's open-eye template at run time from a capture of the pixels
    around the eye ([core.gray_pixels@1]) that includes blinks
    ({!Eye_blink_frames}), so the blink readers work in any room and for any
    player look without a hand-cut crop.

    The window is where the blinks change the pixels most for how much they
    change between blinks: for each template size, the few windows with the
    largest mean change over the closed frames less the mean change over open
    frames, each frame's change lined up on the frame the template is cut from
    (the player sways), each window centred on the change it holds and kept
    clear of the capture's edges (where his other eye may sit, cut off). Each is
    cut from an open frame shortly before the first blink and scored as the
    daemon's [core.template_ncc@1] would on the frames it was cut from, the
    template searched within a few pixels of its window: it must score well on
    the open frames and dip on two blinks. The best such window wins if its own
    dips, over every frame, fall on the 1.017 s tick
    ({!Eye_blink_frames.check_rolls}): the change maps miss the first half of a
    double or long blink, the template does not, and something else that dips (a
    Pokémon's idle animation) does not keep the tick.

    Not a port: the fork cuts its player-eye templates by hand
    ([PokemonBDSP_StaticRng] resources); issue #423. *)

type cut = {
  x : int;  (** the template's top-left corner in the frames' pixels *)
  y : int;
  template : Gray_image.t;
  open_score : float;
      (** the 10th percentile of its best score on open frames *)
  closed_score : float;
      (** the highest of each blink's lowest score: the shallowest dip *)
  rolls : float list;  (** the blinks it was cut on, seconds *)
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

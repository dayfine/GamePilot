(** Where the player's blinks happen in a capture much larger than his eye
    ([core.gray_pixels@1] of one box around the player, the same in every room),
    and the open-eye template {!Eye_template_cut} cuts there: locate, then cut.

    Each frame's few places of largest change ({!Eye_blink_frames.spots}) are
    grouped by where they lie, closer than the eyes are apart (about 33 pixels
    at 1080p): each eye is a group, and so is anything else that moves in the
    box (a flickering light, the legendary's idle animation, the cap's brim that
    the player's breathing moves 22 pixels above his eye in the Genome room). A
    group's frames are closed where its change stands well above its own typical
    change ({!Eye_blink_frames.closed_threshold}), so a place that moves often
    sets no bar for the eye. Each group is a site: a window of the size the cut
    was made for, centred on the group's closed change, with its blinks; a site
    whose blinks fall on the 1.017 s tick comes first. The cut decides on the
    site's own frames and blinks whether it is the eye (the open and blink
    scores).

    Not a port (issue #423). *)

type site = {
  x : int;  (** the window's top-left corner in the capture's pixels *)
  y : int;
  w : int;
  h : int;
  blinks : Eye_blink_frames.found;
      (** its blinks: the frames its change stands well above its own typical
          change *)
}
(** One place where the capture blinks. *)

val width : int
(** 89: a site's width, and the widest capture the cut takes whole. *)

val height : int
(** 87: a site's height, as {!width}. *)

val fits : Eye_change_maps.t -> bool
(** The frames are no larger than a site: the cut takes them whole. *)

val find : Eye_change_maps.t -> site list
(** Where the capture blinks, best first (blinks on the tick, then most rolls,
    then most change), at most three; none when no frame changes. *)

val rolls_seen : Eye_change_maps.t -> int
(** The rolls seen so far where the capture blinks best (its best site, or the
    whole of a small capture), at most one while no site blinks on the tick:
    enough frames for a cut once it reaches two. *)

val crop : Eye_change_maps.t -> site -> Eye_change_maps.t
(** The capture's frames cut to the site's window. *)

val cut : Eye_change_maps.t -> (Eye_template_cut.cut, string) result
(** The template cut at the first site whose frames and blinks pass
    {!Eye_template_cut.cut_blinks}, best first, then at the first of a column of
    site-sized windows down the middle of the capture whose frames pass
    {!Eye_template_cut.cut} (where the whole capture's change finds no eye: a
    Pokémon and the light moving around the player), its corner in the whole
    capture's pixels; a capture no larger than a site is cut whole. [Error] says
    why for each site tried, or that no frame changed enough to be a blink.
    Something else that moves in the box is a site of its own, refused by the
    same checks. *)

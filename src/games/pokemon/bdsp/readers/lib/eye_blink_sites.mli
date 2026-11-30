(** Where the player's blinks happen in a capture much larger than his eye
    ([core.gray_pixels@1] of one box around the player, the same in every room),
    and the open-eye template {!Eye_template_cut} cuts there: locate, then cut.

    Each frame's few places of largest change ({!Eye_blink_frames.spots}) that
    pass the closed-frame threshold are grouped by where they lie: both eyes
    (about 38 pixels apart at 1080p, and they blink together) fall in one group,
    something moving elsewhere in the box (a flickering light, the legendary's
    idle animation above the player) in its own. Each group is a site: a window
    of the size the cut was made for, centred on the group's change, with the
    rolls its frames make. Nothing here says a site is the eye; the cut decides
    that on the site's own frames (the 1.017 s tick, the open and blink scores).

    Not a port (issue #423). *)

type site = {
  x : int;  (** the window's top-left corner in the capture's pixels *)
  y : int;
  w : int;
  h : int;
  rolls : float list;  (** the rolls its closed frames make, seconds *)
}
(** One place where the capture blinks. *)

val width : int
(** 89: a site's width, and the widest capture the cut takes whole. *)

val height : int
(** 87: a site's height, as {!width}. *)

val fits : Eye_change_maps.t -> bool
(** The frames are no larger than a site: the cut takes them whole. *)

val find : Eye_change_maps.t -> site list
(** Where the capture blinks, best first (most rolls, then most change), at most
    three; none when no frame changes enough to be closed. *)

val rolls_seen : Eye_change_maps.t -> int
(** The rolls seen so far where the capture blinks most (its best site, or the
    whole of a small capture): enough frames for a cut once it reaches two. *)

val crop : Eye_change_maps.t -> site -> Eye_change_maps.t
(** The capture's frames cut to the site's window. *)

val cut : Eye_change_maps.t -> (Eye_template_cut.cut, string) result
(** The template cut at the first site whose frames pass
    {!Eye_template_cut.cut}, best first, its corner in the whole capture's
    pixels; a capture no larger than a site is cut whole. [Error] says why for
    each site tried, or that no frame changed enough to be a blink. Something
    else that moves in the box is a site of its own, refused by the same checks.
*)
